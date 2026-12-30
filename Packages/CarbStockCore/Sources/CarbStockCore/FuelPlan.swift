import Foundation

// Fuel plan of one ride: items, bottles, delay and target vs. actual (docs/konzept-karoo.md sections 3 to 5).
// Times are whole minutes of riding time; negative minutes are before the start.

/// Snapshot of a product inside a plan: everything the bike computer shows, so the plan needs no inventory.
public struct PlanProduct: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var flavor: String?
    public var packColor: String?
    public var flavorColor: String?
    /// Raw value of `ProductCategory`; a reader that does not know it still loads the plan.
    public var category: String
    public var hasCaffeine: Bool
    public var hasBicarbonate: Bool
    public var carbsG: Double
    /// Per portion; `nil` = unknown, never counted as 0.
    public var sodiumMg: Double?

    public init(id: UUID = UUID(), name: String, flavor: String? = nil, packColor: String? = nil, flavorColor: String? = nil,
                category: String = ProductCategory.gel.rawValue, hasCaffeine: Bool = false, hasBicarbonate: Bool = false,
                carbsG: Double, sodiumMg: Double? = nil) {
        self.id = id; self.name = name; self.flavor = flavor; self.packColor = packColor; self.flavorColor = flavorColor
        self.category = category; self.hasCaffeine = hasCaffeine; self.hasBicarbonate = hasBicarbonate
        self.carbsG = carbsG; self.sodiumMg = sodiumMg
    }

    public init(_ product: ProductInfo) {
        self.init(id: product.id, name: product.name, flavor: product.flavor, packColor: product.packColor,
                  flavorColor: product.flavorColor, category: product.category.rawValue, hasCaffeine: product.hasCaffeine,
                  hasBicarbonate: product.hasBicarbonate, carbsG: product.category.countsAsFuel ? product.carbsPerPortionG : 0,
                  sodiumMg: product.sodiumPerPortionMg)
    }
}

/// Sodium of several things. Bicarbonate has its own line and does not count towards the target; products without a
/// value are named, so the total reads "at least".
public struct SodiumTotal: Equatable, Sendable {
    public var mg: Double = 0
    public var bicarbonateMg: Double = 0
    public var unknown: [String] = []
    public var isAtLeast: Bool { !unknown.isEmpty }

    public init(mg: Double = 0, bicarbonateMg: Double = 0, unknown: [String] = []) {
        self.mg = mg; self.bicarbonateMg = bicarbonateMg; self.unknown = unknown
    }

    public mutating func add(_ product: PlanProduct, portions: Double) {
        guard let each = product.sodiumMg else {
            if !unknown.contains(product.name) { unknown.append(product.name) }
            return
        }
        if product.hasBicarbonate { bicarbonateMg += each * portions } else { mg += each * portions }
    }

    /// Adds `share` (0...1) of another total; its unknown names only count if any of it does.
    public mutating func add(_ other: SodiumTotal, share: Double = 1) {
        guard share > 0 else { return }
        mg += other.mg * share
        bicarbonateMg += other.bicarbonateMg * share
        unknown += other.unknown.filter { !unknown.contains($0) }
    }
}

public enum Salt {
    /// Sodium in table salt (NaCl): 22.99 / 58.44.
    public static let sodiumShare = 22.99 / 58.44
    /// Sodium in sodium bicarbonate (NaHCO3): 22.99 / 84.007. No dose is ever calculated from body weight.
    public static let bicarbonateSodiumShare = 22.99 / 84.007

    public static func sodiumMg(saltG: Double) -> Double { saltG * 1000 * sodiumShare }
    public static func sodiumMg(bicarbonateG: Double) -> Double { bicarbonateG * 1000 * bicarbonateSodiumShare }
    public static func saltG(sodiumMg: Double) -> Double { sodiumMg / (1000 * sodiumShare) }

    /// What the planned sodium is short of the target over the whole ride; 0 when the target is met.
    public static func shortfallMg(targetPerHourMg: Double, durationMinutes: Int, plannedMg: Double) -> Double {
        max(0, targetPerHourMg * Double(durationMinutes) / 60 - plannedMg)
    }
}

// MARK: - Bottles

public struct BottleIngredient: Codable, Hashable, Sendable {
    public var product: PlanProduct
    public var portions: Double

    public init(_ product: PlanProduct, portions: Double) {
        self.product = product; self.portions = portions
    }
}

/// No ingredients = water.
public struct PlanBottle: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var volumeMl: Double
    public var ingredients: [BottleIngredient]
    public var saltG: Double

    public init(id: UUID = UUID(), volumeMl: Double, ingredients: [BottleIngredient] = [], saltG: Double = 0) {
        self.id = id; self.volumeMl = volumeMl; self.ingredients = ingredients; self.saltG = saltG
    }

    public var carbsG: Double { ingredients.reduce(0) { $0 + $1.product.carbsG * $1.portions } }

    public var sodium: SodiumTotal {
        var total = SodiumTotal(mg: Salt.sodiumMg(saltG: saltG))
        for i in ingredients { total.add(i.product, portions: i.portions) }
        return total
    }

    public func carbsPerSipG(sipMl: Double) -> Double { volumeMl > 0 ? carbsG * sipMl / volumeMl : 0 }
    public func sodiumPerSipMg(sipMl: Double) -> Double { volumeMl > 0 ? sodium.mg * sipMl / volumeMl : 0 }
}

/// What is in one bottle during the ride. Sips are an estimate; a reported level replaces the estimate since the last
/// fill or level.
public struct BottleState: Equatable, Sendable {
    public let volumeMl: Double
    public private(set) var remainingMl: Double
    public private(set) var remainingCarbsG: Double
    /// Sodium of what is in the bottle now, with bicarbonate and unknown values kept apart.
    private var content: SodiumTotal
    /// Drunk up to the last fill or level.
    private var settledCarbsG = 0.0, settledSodium = SodiumTotal()
    private var sippedMl = 0.0

    public init(_ bottle: PlanBottle) {
        volumeMl = bottle.volumeMl
        remainingMl = bottle.volumeMl
        remainingCarbsG = bottle.carbsG
        content = bottle.sodium
    }

    public var remainingSodiumMg: Double { content.mg }
    private func share(of ml: Double) -> Double { remainingMl > 0 ? min(1, max(0, ml / remainingMl)) : 0 }
    public var drunkCarbsG: Double { settledCarbsG + remainingCarbsG * share(of: sippedMl) }
    public var drunkSodium: SodiumTotal {
        var total = settledSodium
        total.add(content, share: share(of: sippedMl))
        return total
    }
    public var drunkSodiumMg: Double { drunkSodium.mg }

    public mutating func drink(sips: Int, sipMl: Double) {
        sippedMl = max(0, min(remainingMl, sippedMl + Double(sips) * sipMl))
    }

    /// `fraction` of the bottle that is still full.
    public mutating func level(_ fraction: Double) {
        let left = min(remainingMl, max(0, fraction) * volumeMl)
        let gone = share(of: remainingMl - left)
        settledCarbsG += remainingCarbsG * gone
        settledSodium.add(content, share: gone)
        remainingCarbsG *= 1 - gone
        content.mg *= 1 - gone
        content.bicarbonateMg *= 1 - gone
        // Nothing of it is left in the next fill.
        if gone >= 1 { content.unknown = [] }
        remainingMl = left
        sippedMl = 0
    }

    /// Rest plus the new ingredients, topped up to full. What went in counts when it is drunk, not now.
    public mutating func refill(_ ingredients: [BottleIngredient] = [], saltG: Double = 0) {
        // Sips since the last level are gone.
        level(volumeMl > 0 ? (remainingMl - sippedMl) / volumeMl : 0)
        let added = PlanBottle(volumeMl: volumeMl, ingredients: ingredients, saltG: saltG)
        remainingCarbsG += added.carbsG
        content.add(added.sodium)
        remainingMl = volumeMl
    }
}

// MARK: - Plan

/// Where an item sits: riding time, or a place on the route that also carries its planned time.
public struct PlanAnchor: Codable, Hashable, Sendable {
    public var minute: Int
    public var meters: Double?

    public init(minute: Int, meters: Double? = nil) {
        self.minute = minute; self.meters = meters
    }
}

public enum PlanItemKind: String, Codable, Sendable { case eat, drink, refill, water }

public struct PlanItem: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var kind: PlanItemKind
    public var anchor: PlanAnchor
    public var product: PlanProduct?
    public var portions: Double
    public var bottleID: UUID?
    public var sips: Int?
    /// Changed by hand: a new suggestion leaves it alone.
    public var isPinned: Bool

    public init(id: UUID = UUID(), kind: PlanItemKind = .eat, anchor: PlanAnchor, product: PlanProduct? = nil,
                portions: Double = 1, bottleID: UUID? = nil, sips: Int? = nil, isPinned: Bool = false) {
        self.id = id; self.kind = kind; self.anchor = anchor; self.product = product; self.portions = portions
        self.bottleID = bottleID; self.sips = sips; self.isPinned = isPinned
    }
}

public enum DelayMode: String, Codable, Sendable { case protectGap, fixed, shiftAll }

/// The plan as it travels from the phone to the bike computer (JSON, `formatVersion`). Unknown fields are ignored;
/// the route itself is not part of it.
public struct FuelPlan: Codable, Hashable, Sendable, Identifiable {
    public static let currentFormatVersion = 1

    public var formatVersion: Int
    public var id: UUID
    public var revision: Int
    public var title: String
    public var sport: String
    public var durationMinutes: Int
    public var distanceMeters: Double?
    /// `nil` = unknown, not 0.
    public var elevationGainMeters: Double?
    public var builtWithRoute: Bool
    public var carbsPerHourG: Double
    public var sodiumPerHourMg: Double?
    public var sipMl: Double
    public var drinkIntervalMinutes: Int
    public var delayMode: DelayMode
    public var minGapMinutes: Int
    public var items: [PlanItem]
    public var bottles: [PlanBottle]
    public var reserve: [BottleIngredient]

    public init(id: UUID = UUID(), revision: Int = 1, title: String, sport: String = "cycling", durationMinutes: Int,
                distanceMeters: Double? = nil, elevationGainMeters: Double? = nil, builtWithRoute: Bool = false,
                carbsPerHourG: Double, sodiumPerHourMg: Double? = nil, sipMl: Double = 30, drinkIntervalMinutes: Int = 15,
                delayMode: DelayMode = .protectGap, minGapMinutes: Int = 20, items: [PlanItem] = [],
                bottles: [PlanBottle] = [], reserve: [BottleIngredient] = []) {
        formatVersion = Self.currentFormatVersion
        self.id = id; self.revision = revision; self.title = title; self.sport = sport
        self.durationMinutes = durationMinutes; self.distanceMeters = distanceMeters
        self.elevationGainMeters = elevationGainMeters; self.builtWithRoute = builtWithRoute
        self.carbsPerHourG = carbsPerHourG; self.sodiumPerHourMg = sodiumPerHourMg; self.sipMl = sipMl
        self.drinkIntervalMinutes = drinkIntervalMinutes; self.delayMode = delayMode; self.minGapMinutes = minGapMinutes
        self.items = items; self.bottles = bottles; self.reserve = reserve
    }

    public enum FormatError: Error, Equatable { case unknownVersion(Int) }

    public static func decode(_ data: Data) throws -> FuelPlan {
        struct Header: Decodable { var formatVersion: Int }
        let version = try JSONDecoder().decode(Header.self, from: data).formatVersion
        guard version == currentFormatVersion else { throw FormatError.unknownVersion(version) }
        return try JSONDecoder().decode(FuelPlan.self, from: data)
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(self)
    }

    /// Sodium of everything planned: eaten items and bottle contents.
    public var sodium: SodiumTotal {
        var total = SodiumTotal()
        for item in items where item.kind == .eat {
            if let product = item.product { total.add(product, portions: item.portions) }
        }
        for bottle in bottles { total.add(bottle.sodium) }
        return total
    }

    /// Carbs of an item: what is eaten, or the planned sips from its bottle. A refill counts when it is drunk.
    public func carbsG(of item: PlanItem) -> Double {
        switch item.kind {
        case .eat: (item.product?.carbsG ?? 0) * item.portions
        case .drink:
            bottles.first { $0.id == item.bottleID }.map { $0.carbsPerSipG(sipMl: sipMl) * Double(item.sips ?? 0) } ?? 0
        case .refill, .water: 0
        }
    }

    /// Target: everything due up to `minute`, planned sips included.
    public func targetCarbsG(atMinute minute: Int) -> Double {
        items.filter { $0.anchor.minute <= minute }.reduce(0) { $0 + carbsG(of: $1) }
    }

    /// Drink reminders: every `drinkIntervalMinutes` with the sips that empty the bottles evenly over the ride.
    public func drinkMoments() -> [PlanItem] {
        guard drinkIntervalMinutes > 0, sipMl > 0 else { return [] }
        let times = Array(stride(from: drinkIntervalMinutes, to: durationMinutes, by: drinkIntervalMinutes))
        guard !times.isEmpty else { return [] }
        // Every bottle with something in it, salt and electrolytes included; plain water needs no reminder.
        let sipsPerBottle = bottles.map { bottle in
            guard bottle.saltG > 0 || bottle.ingredients.contains(where: { $0.portions > 0 }),
                  bottle.volumeMl.isFinite, bottle.volumeMl > 0 else { return 0 }
            return Int((bottle.volumeMl / sipMl).rounded(.down))
        }
        let total = sipsPerBottle.reduce(0, +)
        guard total > 0 else { return [] }
        var moments: [PlanItem] = []
        var bottle = 0, usedOfBottle = 0, given = 0
        for (index, minute) in times.enumerated() {
            var open = total * (index + 1) / times.count - given
            given += open
            while open > 0 {
                let take = min(open, sipsPerBottle[bottle] - usedOfBottle)
                if take > 0 {
                    moments.append(PlanItem(kind: .drink, anchor: PlanAnchor(minute: minute), portions: 0,
                                            bottleID: bottles[bottle].id, sips: take))
                    open -= take
                    usedOfBottle += take
                }
                if usedOfBottle >= sipsPerBottle[bottle] { bottle += 1; usedOfBottle = 0 }
            }
        }
        return moments
    }

    /// When the open eat items are due, given what was actually eaten (item id to riding minute) and skipped.
    public func dueMinutes(eaten: [UUID: Int], skipped: Set<UUID> = []) -> [UUID: Int] {
        let ordered = items.filter { $0.kind == .eat && $0.anchor.minute >= 0 }.sorted { $0.anchor.minute < $1.anchor.minute }
        // The last meal by time counts, which need not be the last one in plan order.
        let delay = ordered.compactMap { item in eaten[item.id].map { (at: $0, late: max(0, $0 - item.anchor.minute)) } }
            .max { $0.at < $1.at }?.late ?? 0
        var earliest = eaten.values.max().map { $0 + minGapMinutes }
        var result: [UUID: Int] = [:]
        for item in ordered where eaten[item.id] == nil && !skipped.contains(item.id) {
            let planned = item.anchor.minute
            let due: Int = switch delayMode {
            case .fixed: planned
            case .shiftAll: max(planned + delay, earliest ?? 0)
            case .protectGap: max(planned, earliest ?? 0)
            }
            result[item.id] = due
            if delayMode == .protectGap { earliest = due + minGapMinutes }
        }
        return result
    }
}

// MARK: - Ride log

/// Like stock movements, log entries are never changed, only retracted.
public struct RideLogEntry: Codable, Hashable, Sendable, Identifiable {
    public enum Kind: String, Codable, Sendable { case eaten, sips, level, refilled, skipped, retracted }

    public var id: UUID
    public var kind: Kind
    public var minute: Int
    public var itemID: UUID?
    /// Set for `eaten`: the planned product, the swapped one or an extra one.
    public var product: PlanProduct?
    public var portions: Double
    public var bottleID: UUID?
    public var sips: Int?
    public var level: Double?
    public var ingredients: [BottleIngredient]
    /// Salt added by a `refilled` entry; absent in logs without salt.
    public var saltG: Double?
    /// The entry that `retracted` takes back.
    public var retracts: UUID?

    public init(id: UUID = UUID(), kind: Kind, minute: Int, itemID: UUID? = nil, product: PlanProduct? = nil,
                portions: Double = 1, bottleID: UUID? = nil, sips: Int? = nil, level: Double? = nil,
                ingredients: [BottleIngredient] = [], saltG: Double? = nil, retracts: UUID? = nil) {
        self.id = id; self.kind = kind; self.minute = minute; self.itemID = itemID; self.product = product
        self.portions = portions; self.bottleID = bottleID; self.sips = sips; self.level = level
        self.ingredients = ingredients; self.saltG = saltG; self.retracts = retracts
    }
}

public struct RideTotals: Equatable, Sendable {
    public var carbsG: Double
    public var sodium: SodiumTotal
}

extension FuelPlan {
    /// Actual: confirmed food plus what left the bottles.
    public func actual(_ log: [RideLogEntry]) -> RideTotals {
        let retracted = Set(log.compactMap(\.retracts))
        var carbs = 0.0
        var sodium = SodiumTotal()
        var states = Dictionary(bottles.map { ($0.id, BottleState($0)) }, uniquingKeysWith: { a, _ in a })
        for entry in log where entry.kind != .retracted && !retracted.contains(entry.id) {
            switch entry.kind {
            case .eaten:
                guard let product = entry.product else { continue }
                carbs += product.carbsG * entry.portions
                sodium.add(product, portions: entry.portions)
            case .sips: entry.bottleID.map { states[$0]?.drink(sips: entry.sips ?? 0, sipMl: sipMl) }
            case .level: entry.bottleID.map { states[$0]?.level(entry.level ?? 0) }
            case .refilled: entry.bottleID.map { states[$0]?.refill(entry.ingredients, saltG: entry.saltG ?? 0) }
            case .skipped, .retracted: break
            }
        }
        for state in bottles.compactMap({ states[$0.id] }) {
            carbs += state.drunkCarbsG
            sodium.add(state.drunkSodium)
        }
        return RideTotals(carbsG: carbs, sodium: sodium)
    }
}
