import Foundation
import Testing
@testable import CarbStockCore

/// Quick booking of powder in quarter portions and removal over batches by best-before date.
@Suite struct QuickBookingTests {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    let today = CalendarDay(year: 2026, month: 12, day: 30)
    let product = UUID()

    private func batch(_ days: Int?, archived: Bool = false) -> BatchInfo {
        BatchInfo(productID: product, purchaseDate: today, quantityPurchased: 1,
                  expiryDate: days.map { today.adding(days: $0) }, isArchived: archived)
    }

    private func ledger(_ stock: [(BatchInfo, Int)]) -> Ledger {
        Ledger(stock.map { Movement(batchID: $0.0.id, type: .purchase, delta: $0.1, occurredAt: t0) })
    }

    // MARK: Quarter portion

    @Test(arguments: [(33.0, 8), (40.0, 10), (30.0, 8), (52.0, 13), (50.0, 13), (2.0, 1), (1.0, 1)])
    func quarterPortionIsRoundedToWholeGrams(portion: Double, grams: Int) {
        #expect(QuickBooking.step(unit: .gram, portion: portion) == grams)
    }

    @Test func pieceGoodsStepByOne() {
        #expect(QuickBooking.step(unit: .piece, portion: 1) == 1)
    }

    @Test(arguments: [(0.25, 8), (0.5, 17), (0.75, 25), (1.0, 33), (2.0, 66)])
    func portionsInGrams(portions: Double, grams: Int) {
        #expect(QuickBooking.amount(portions: portions, portion: 33) == grams)
    }

    // MARK: Taking the rest

    @Test func minusTakesAQuarterWhileEnoughIsLeft() {
        #expect(QuickBooking.removal(unit: .gram, portion: 33, usable: 900) == 8)
        #expect(QuickBooking.removal(unit: .gram, portion: 33, usable: 8) == 8)
    }

    @Test func minusTakesTheRestWhenLessThanAQuarterIsLeft() {
        #expect(QuickBooking.removal(unit: .gram, portion: 33, usable: 5) == 5)
        #expect(QuickBooking.removal(unit: .gram, portion: 33, usable: 0) == 0)
        #expect(QuickBooking.removal(unit: .piece, portion: 1, usable: -1) == 0)
    }

    // MARK: Over several batches, earliest best-before first

    @Test func usableStockLeavesOutExpiredAndArchivedBatches() {
        let soon = batch(3), late = batch(90), none = batch(nil), expired = batch(-1), archived = batch(30, archived: true)
        let l = ledger([(soon, 5), (late, 10), (none, 7), (expired, 100), (archived, 100)])
        #expect(FEFO.usableQuantity(productID: product, batches: [soon, late, none, expired, archived],
                                    ledger: l, today: today) == 22)
    }

    @Test func restOfOneBatchAndTheNextOneAreTakenInBestBeforeOrder() {
        let late = batch(90), soon = batch(3)
        let l = ledger([(late, 100), (soon, 5)])
        let result = FEFO.allocate(quantity: 8, productID: product, batches: [late, soon], ledger: l,
                                   today: today, occurredAt: t0)
        #expect(result.movements.map(\.batchID) == [soon.id, late.id])
        #expect(result.movements.map(\.delta) == [-5, -3])
        #expect(result.shortfall == 0)
    }

    // MARK: Portions in stock

    @Test(arguments: [(900, 33.0, 109), (33, 33.0, 4), (17, 33.0, 2), (0, 33.0, 0), (-5, 33.0, 0)])
    func stockInQuarterPortions(stock: Int, portion: Double, quarters: Int) {
        #expect(QuickBooking.quarters(stock: stock, portion: portion) == quarters)
    }
}
