import CarbStockCore
import Foundation
import SwiftData

/// All inventory writes (spec 4.1, 5.4, 9.4). Movements are only ever inserted, never edited.
/// Stock is always Σ delta and never stored.
@MainActor
final class InventoryService {
    enum Failure: Error, Equatable {
        case invalid([ProductDraft.Problem])
        case quantityNotPositive
        case wrongMovementType
        case noBatch
        /// The unit can only change while nothing has been booked (bookings are counted in it).
        case unitLocked
        /// Not enough usable (not expired, not archived) stock; `shortfall` base units could not be served.
        case insufficientStock(shortfall: Int)
    }

    let context: ModelContext
    private let today: () -> CalendarDay
    private let now: () -> Date

    init(context: ModelContext,
         today: @escaping () -> CalendarDay = { CalendarDay(Date.now, in: .current) },
         now: @escaping () -> Date = { Date.now }) {
        self.context = context
        self.today = today
        self.now = now
    }

    // MARK: Reading

    /// Read view over all movements (5.9): idempotency dedup and reversal rules live in the Core.
    func ledger() -> Ledger {
        let all = (try? context.fetch(FetchDescriptor<StockMovement>())) ?? []
        return Ledger(all.compactMap(\.info))
    }

    func stock(of batch: Batch, ledger: Ledger? = nil) -> Int { (ledger ?? self.ledger()).quantity(ofBatch: batch.id) }

    /// Stock of the product over its non-archived batches.
    func stock(of product: Product, ledger: Ledger? = nil) -> Int {
        let l = ledger ?? self.ledger()
        return activeBatches(of: product).reduce(0) { $0 + l.quantity(ofBatch: $1.id) }
    }

    func activeBatches(of product: Product) -> [Batch] { (product.batches ?? []).filter { !$0.isArchived } }

    func summary(of product: Product, ledger: Ledger? = nil) -> ProductSummary {
        let l = ledger ?? self.ledger()
        let batches = activeBatches(of: product)
        let withStock = batches.filter { l.quantity(ofBatch: $0.id) > 0 }
        let total = batches.reduce(0) { $0 + l.quantity(ofBatch: $1.id) }
        let expiries = withStock.map { $0.expiryDay.flatMap(CalendarDay.init(isoString:)) }
        return ProductSummary(
            id: product.id, name: product.name, brand: product.brand, flavor: product.flavor,
            hasCaffeine: product.hasCaffeine, hasLactate: product.hasLactate, category: product.category,
            baseUnit: product.baseUnit, portionAmount: product.portionAmount, sodiumPerPortionMg: product.sodiumPerPortionMg,
            hasBicarbonate: product.hasBicarbonate, isCarbFree: product.carbsPerPortionG == 0,
            sodiumTotalMg: product.sodiumPerPortionMg.map { Double(total) * $0 / product.info.portionAmount },
            isArchived: product.isArchived, rating: product.ownRating.stars, stock: total,
            carbsTotalG: Double(total) * product.info.carbsPerBaseUnit,
            earliestExpiry: expiries.compactMap { $0 }.min(), batchesWithStock: expiries)
    }

    // MARK: Creating

    /// Product + first batch + purchase movement in one go (4.1). Without a quantity only the product is created.
    @discardableResult
    func createProduct(_ draft: ProductDraft) throws -> Product {
        let problems = draft.problems
        guard problems.isEmpty else { throw Failure.invalid(problems) }
        let brand = draft.brand.trimmingCharacters(in: .whitespaces)
        let product = Product(name: draft.name.trimmingCharacters(in: .whitespaces),
                              brand: brand.isEmpty ? nil : brand, flavor: Flavor.normalised(draft.flavor), category: draft.category,
                              baseUnit: draft.baseUnit, portionAmount: draft.effectivePortion,
                              carbsPerPortionG: draft.carbsPerPortionG ?? 0, glucoseFructoseRatio: draft.glucoseFructoseRatio,
                              hasCaffeine: draft.category == .gel && draft.hasCaffeine,
                              hasLactate: draft.category == .gel && draft.hasLactate,
                              barcode: try Self.normalisedBarcode(draft.barcode))
        product.sodiumPerPortionMg = draft.sodiumPerPortionMg
        product.hasBicarbonate = draft.hasBicarbonate
        product.caffeinePerPortionMg = draft.effectiveCaffeineMg
        product.packColor = draft.packColor.storage(flavor: product.flavor, current: nil)
        product.flavorColor = draft.flavorColor.storage(flavor: product.flavor, current: nil)
        context.insert(product)
        if draft.quantity > 0 {
            try insertBatch(for: product, quantity: draft.quantity, totalPriceCents: draft.totalPriceCents,
                            purchaseDay: draft.purchaseDay, expiry: draft.expiry, source: draft.source)
        }
        try context.save()
        return product
    }

    @discardableResult
    func addBatch(to product: Product, quantity: Int, totalPriceCents: Int? = nil, purchaseDay: CalendarDay? = nil,
                  expiry: CalendarDay? = nil, source: String = "") throws -> Batch {
        guard quantity > 0 else { throw Failure.quantityNotPositive }
        let batch = try insertBatch(for: product, quantity: quantity, totalPriceCents: totalPriceCents,
                                    purchaseDay: purchaseDay, expiry: expiry, source: source)
        try context.save()
        return batch
    }

    @discardableResult
    private func insertBatch(for product: Product, quantity: Int, totalPriceCents: Int?, purchaseDay: CalendarDay?,
                             expiry: CalendarDay?, source: String) throws -> Batch {
        let trimmed = source.trimmingCharacters(in: .whitespaces)
        let batch = Batch(product: product, purchaseDay: purchaseDay ?? today(), quantityPurchased: quantity,
                          totalPriceCents: totalPriceCents, expiryDay: expiry, source: trimmed.isEmpty ? nil : trimmed)
        context.insert(batch)
        context.insert(StockMovement(batch: batch, type: .purchase, delta: quantity, occurredAt: now(),
                                     idempotencyKey: IdempotencyKey.purchase(batchID: batch.id)))
        product.updatedAt = now()
        return batch
    }

    // MARK: Editing

    /// Master data of an existing product. Quantity and batch fields of the draft are ignored; bookings stay untouched.
    func update(_ product: Product, with draft: ProductDraft) throws {
        let problems = draft.problems
        guard problems.isEmpty else { throw Failure.invalid(problems) }
        guard draft.baseUnit == product.baseUnit || !hasBookings(product) else { throw Failure.unitLocked }
        let barcode = try Self.normalisedBarcode(draft.barcode)
        let brand = draft.brand.trimmingCharacters(in: .whitespaces)
        product.name = draft.name.trimmingCharacters(in: .whitespaces)
        product.brand = brand.isEmpty ? nil : brand
        product.flavor = Flavor.normalised(draft.flavor)
        // A category from a newer version reads as `.gel`; saving that fallback would overwrite it.
        if ProductCategory(rawValue: product.categoryRaw) != nil || draft.category != .gel {
            product.categoryRaw = draft.category.rawValue
        }
        product.baseUnitRaw = draft.baseUnit.rawValue
        product.portionAmount = draft.effectivePortion
        product.carbsPerPortionG = draft.carbsPerPortionG ?? 0
        product.sodiumPerPortionMg = draft.sodiumPerPortionMg
        product.hasBicarbonate = draft.hasBicarbonate
        product.glucoseFructoseRatio = draft.glucoseFructoseRatio
        product.hasCaffeine = draft.category == .gel && draft.hasCaffeine
        product.caffeinePerPortionMg = draft.effectiveCaffeineMg
        product.hasLactate = draft.category == .gel && draft.hasLactate
        product.barcode = barcode
        product.packColor = draft.packColor.storage(flavor: product.flavor, current: product.packColor)
        product.flavorColor = draft.flavorColor.storage(flavor: product.flavor, current: product.flavorColor)
        product.updatedAt = now()
        try context.save()
    }

    // MARK: Own rating

    /// Tapping a star rates the product; tapping the chosen star again clears the rating.
    func rate(_ product: Product, tapping star: Int) throws {
        product.rating = ProductRating.tapping(star, current: product.rating)
        product.updatedAt = now()
        try context.save()
    }

    /// Kept as typed (a trailing space belongs to the next word); only a blank note is no note.
    func setRatingNote(_ note: String, on product: Product) throws {
        let value = note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : note
        guard value != product.ratingNote else { return }
        product.ratingNote = value
        product.updatedAt = now()
        try context.save()
    }

    /// Price, best-before, purchase day and source of a batch. The quantity comes from bookings and is not editable.
    func updateBatch(_ batch: Batch, totalPriceCents: Int?, expiry: CalendarDay?, purchaseDay: CalendarDay,
                     source: String) throws {
        if let totalPriceCents, totalPriceCents < 0 { throw Failure.invalid([.priceNegative]) }
        let trimmed = source.trimmingCharacters(in: .whitespaces)
        batch.totalPriceCents = totalPriceCents
        batch.expiryDay = expiry?.isoString
        batch.purchaseDay = purchaseDay.isoString
        batch.source = trimmed.isEmpty ? nil : trimmed
        batch.updatedAt = now()
        batch.product?.updatedAt = now()
        try context.save()
    }

    // MARK: Booking

    /// Outflow (consume/discard/expire) or inflow (return) on one batch; `quantity` is always positive.
    @discardableResult
    func book(_ type: MovementType, quantity: Int, on batch: Batch, note: String? = nil) throws -> StockMovement {
        guard quantity > 0 else { throw Failure.quantityNotPositive }
        let delta: Int
        switch type {
        case .consume, .discard, .expire, .pack: delta = -quantity
        case .return: delta = quantity
        default: throw Failure.wrongMovementType
        }
        try requireStock(for: delta, on: batch)
        let movement = insertMovement(type, delta: delta, on: batch, note: note)
        try context.save()
        return movement
    }

    /// Inventory correction (adjust) by a signed delta.
    @discardableResult
    func adjust(by delta: Int, on batch: Batch, note: String? = nil) throws -> StockMovement {
        guard delta != 0 else { throw Failure.quantityNotPositive }
        try requireStock(for: delta, on: batch)
        let movement = insertMovement(.adjust, delta: delta, on: batch, note: note)
        try context.save()
        return movement
    }

    /// A booking never takes out more than the batch holds; negative stock stays a sync conflict only (TV-8).
    private func requireStock(for delta: Int, on batch: Batch) throws {
        guard delta < 0 else { return }
        let shortfall = -delta - max(0, stock(of: batch))
        if shortfall > 0 { throw Failure.insufficientStock(shortfall: shortfall) }
    }

    /// "Korrektur buchen" for a negative batch: an adjust that brings it back to 0.
    func correctNegative(_ batch: Batch) throws {
        let current = stock(of: batch)
        guard current < 0 else { return }
        try adjust(by: -current, on: batch, note: "Korrektur Konflikt")
    }

    /// Zähl-Durchgang (Spec 4.6): plan for the counted stock of one product (Core).
    private func countPlan(counted: Int, for product: Product) -> [CountAdjustment] {
        InventoryCount.plan(counted: counted, batches: activeBatches(of: product).compactMap(\.info),
                            ledger: ledger(), today: today())
    }

    /// Difference between the counted and the expected stock (counted − expected), for the preview before booking.
    func countDifference(counted: Int, for product: Product) -> Int {
        counted - stock(of: product)
    }

    /// Books only the difference as `adjust` with the note "Inventur", in one save. Empty when nothing differs.
    @discardableResult
    func applyCount(_ counted: Int, to product: Product) throws -> [StockMovement] {
        let batches = activeBatches(of: product)
        let movements = countPlan(counted: counted, for: product).compactMap { a in
            batches.first { $0.id == a.batchID }.map { insertMovement(.adjust, delta: a.delta, on: $0, note: "Inventur") }
        }
        if !movements.isEmpty { try context.save() }
        return movements
    }

    /// Stock that can be taken out: batches that are neither archived nor expired.
    func usableStock(of product: Product, ledger: Ledger? = nil) -> Int {
        FEFO.usableQuantity(productID: product.id, batches: activeBatches(of: product).compactMap(\.info),
                            ledger: ledger ?? self.ledger(), today: today())
    }

    /// Quick booking minus/plus: one piece, or a quarter portion of powder. Minus takes the rest if less is left.
    func quickBook(_ direction: Int, on product: Product) throws {
        let unit = product.baseUnit, portion = product.portionAmount
        guard direction < 0 else { return try move(QuickBooking.step(unit: unit, portion: portion), of: product) }
        let amount = QuickBooking.removal(unit: unit, portion: portion, usable: usableStock(of: product))
        guard amount > 0 else {
            throw Failure.insufficientStock(shortfall: QuickBooking.step(unit: unit, portion: portion))
        }
        try move(-amount, of: product)
    }

    /// A signed amount on the product: minus is taken out by best-before date (FEFO), plus returns to the first
    /// usable batch (fallback: first batch at all).
    func move(_ delta: Int, of product: Product) throws {
        guard delta > 0 else { return try removeFEFO(quantity: -delta, from: product) }
        let day = today()
        let infos = activeBatches(of: product).compactMap { b in b.info.map { (b, $0) } }
            .sorted { BatchInfo.fefoPrecedes($0.1, $1.1) }
        let usable = infos.first { $0.1.useDespiteExpiry || Expiry.status(expiry: $0.1.expiryDate, today: day) != .expired }
        guard let batch = (usable ?? infos.first)?.0 else { throw Failure.noBatch }
        try book(.return, quantity: delta, on: batch)
    }

    /// Outflow over several batches in FEFO order (TV-5). Nothing is booked if the usable stock is too small.
    func removeFEFO(quantity: Int, reason: MovementType = .consume, from product: Product) throws {
        guard quantity > 0 else { throw Failure.quantityNotPositive }
        guard [.consume, .discard, .expire].contains(reason) else { throw Failure.wrongMovementType }
        let parts = try allocate(quantity, type: reason, from: product)
        guard !parts.isEmpty else { throw Failure.noBatch }
        try context.save()
    }

    /// Core FEFO allocation, inserted as movements (not yet saved). Throws before inserting anything on shortfall.
    private func allocate(_ quantity: Int, type: MovementType, from product: Product) throws -> [StockMovement] {
        let batches = activeBatches(of: product)
        let result = FEFO.allocate(quantity: quantity, productID: product.id, batches: batches.compactMap(\.info),
                                   ledger: ledger(), today: today(), type: type, occurredAt: now())
        guard result.shortfall == 0 else { throw Failure.insufficientStock(shortfall: result.shortfall) }
        return result.movements.compactMap { m in
            batches.first { $0.id == m.batchID }.map { insertMovement(type, delta: m.delta, on: $0, note: nil) }
        }
    }

    /// Storno (5.4, 5.9): books the counter movement of `movement`; counts at most once per original (Core).
    @discardableResult
    func reverse(_ movement: StockMovement, note: String? = nil) throws -> StockMovement {
        guard let batch = movement.batch else { throw Failure.noBatch }
        let counter = StockMovement(batch: batch, type: .reversal, delta: -movement.delta, occurredAt: now(),
                                    reversesMovementID: movement.id, referenceID: movement.referenceID, note: note)
        context.insert(counter)
        batch.product?.updatedAt = now()
        try context.save()
        return counter
    }

    /// All batches with stock as the "Verbrauch zuerst" list (AC-H3), straight from the Core.
    func useFirst(thresholds: ExpiryThresholds = .standard) -> [UseFirstEntry] {
        let products = (try? context.fetch(FetchDescriptor<Product>())) ?? []
        let batches = products.flatMap { $0.batches ?? [] }
        return UseFirstList.build(products: products.map(\.info), batches: batches.compactMap(\.info),
                                  ledger: ledger(), today: today(), thresholds: thresholds)
    }

    /// Planned expiry reminders for the current state (pure Core planning, spec 8.2).
    func reminderPlan(hour: Int, minute: Int, now: Date, calendar: Calendar = .current) -> [ReminderPlan] {
        let products = (try? context.fetch(FetchDescriptor<Product>())) ?? []
        let parts = calendar.dateComponents([.hour, .minute], from: now)
        return ReminderPlanner.plan(products: products.map(\.info),
                                    batches: products.flatMap { $0.batches ?? [] }.compactMap(\.info),
                                    ledger: ledger(), today: today(),
                                    minuteOfDay: (parts.hour ?? 0) * 60 + (parts.minute ?? 0), hour: hour, minute: minute)
    }

    /// Dispose an expired batch (AC-H4): `expire` booking of the whole remaining quantity, idempotent per batch.
    @discardableResult
    func dispose(_ batch: Batch) throws -> StockMovement? {
        let remaining = stock(of: batch)
        guard remaining > 0 else { return nil }
        // Stock can come back after a disposal (correction, inflow). The next disposal needs its own key, otherwise
        // nothing is booked. Two devices in the same state derive the same key.
        let base = IdempotencyKey.expire(batchID: batch.id)
        let disposals = Set((batch.movements ?? []).compactMap(\.idempotencyKey).filter { $0.hasPrefix(base) }).count
        let key = disposals == 0 ? base : "\(base):\(disposals)"
        let movement = insertMovement(.expire, delta: -remaining, on: batch, note: nil)
        movement.idempotencyKey = key
        try context.save()
        return movement
    }

    func setUseDespiteExpiry(_ value: Bool, on batch: Batch) throws {
        batch.useDespiteExpiry = value
        batch.updatedAt = now()
        try context.save()
    }

    @discardableResult
    private func insertMovement(_ type: MovementType, delta: Int, on batch: Batch, note: String?) -> StockMovement {
        let movement = StockMovement(batch: batch, type: type, delta: delta, occurredAt: now(), note: note)
        context.insert(movement)
        batch.product?.updatedAt = now()
        return movement
    }

    // MARK: Archiving (9.4, AC-B4)

    enum RemovalResult: Equatable { case archived, deleted }

    func hasBookings(_ product: Product) -> Bool {
        (product.batches ?? []).contains { !($0.movements ?? []).isEmpty }
    }

    /// "Delete" = archive when movements exist; hard delete only for something never booked.
    @discardableResult
    func remove(_ product: Product) throws -> RemovalResult {
        if hasBookings(product) {
            product.isArchived = true
            product.updatedAt = now()
            try context.save()
            return .archived
        }
        context.delete(product)
        try context.save()
        return .deleted
    }

    func restore(_ product: Product) throws {
        product.isArchived = false
        product.updatedAt = now()
        try context.save()
    }

    func setArchived(_ archived: Bool, batch: Batch) throws {
        batch.isArchived = archived
        batch.updatedAt = now()
        try context.save()
    }
}

extension InventoryService {
    /// Merkt den eigenen Katalog-Beitrag am Produkt, damit das Detail ihn später zeigt (Spec 4.8).
    func recordCatalogContribution(_ record: CatalogContribution, on product: Product) throws {
        product.catalogContributedAt = record.date
        product.catalogContributedValues = record.values
        try context.save()
    }
}

enum Flavor {
    /// Getrimmt; leer wird zu nil.
    static func normalised(_ s: String?) -> String? {
        guard let t = s?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        return t
    }
}
