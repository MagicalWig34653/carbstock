import CarbStockCore
import Foundation
import SwiftData
import Testing
@testable import CarbStock

/// B1: a product and its batches can be edited; bookings stay untouched and the unit is locked once booked.
@MainActor
@Suite struct ProductEditTests {
    let container: ModelContainer // keep alive: the context does not retain it
    let context: ModelContext
    let service: InventoryService

    init() {
        container = Stores.make(inMemory: true).container
        context = container.mainContext
        let day = CalendarDay(year: 2026, month: 12, day: 25)
        service = InventoryService(context: context, today: { day })
    }

    private func gel(quantity: Int = 0) throws -> Product {
        var d = ProductDraft()
        d.name = "Gel"; d.brand = "Marke"; d.category = .gel; d.carbsPerPortionG = 25; d.quantity = quantity
        d.hasCaffeine = true; d.glucoseFructoseRatio = 0.8
        return try service.createProduct(d)
    }

    @Test func draftOfAProductRoundTrips() throws {
        let p = try gel()
        let draft = ProductDraft(p)
        #expect(draft.problems.isEmpty)
        try service.update(p, with: draft)
        #expect(ProductDraft(p) == draft)
    }

    @Test func updateChangesMasterDataAndKeepsBookings() throws {
        let p = try gel(quantity: 6)
        let before = try #require(p.batches?.first?.movements).map(\.delta)
        var d = ProductDraft(p)
        d.name = " Gel 160 "; d.brand = ""; d.category = .drink; d.carbsPerPortionG = 40
        d.glucoseFructoseRatio = nil; d.flavor = "Zitrone"; d.barcode = "4006381333931"
        try service.update(p, with: d)
        #expect(p.name == "Gel 160")
        #expect(p.brand == nil)
        #expect(p.category == .drink)
        #expect(p.carbsPerPortionG == 40)
        #expect(p.glucoseFructoseRatio == nil)
        #expect(p.flavor == "Zitrone")
        #expect(p.barcode == "4006381333931")
        #expect(!p.hasCaffeine) // additives belong to gels only
        #expect(p.batches?.first?.movements?.map(\.delta) == before)
        #expect(service.summary(of: p).carbsTotalG == 240)
    }

    @Test func unitIsLockedOnceSomethingWasBooked() throws {
        let p = try gel(quantity: 6)
        var d = ProductDraft(p)
        d.baseUnit = .gram; d.portionAmount = 40
        #expect(throws: InventoryService.Failure.unitLocked) { try service.update(p, with: d) }
        #expect(p.baseUnit == .piece)
    }

    @Test func unitCanChangeWhileNothingIsBooked() throws {
        let p = try gel()
        var d = ProductDraft(p)
        d.baseUnit = .gram; d.portionAmount = 40
        try service.update(p, with: d)
        #expect(p.baseUnit == .gram)
        #expect(p.portionAmount == 40)
    }

    @Test func invalidInputChangesNothing() throws {
        let p = try gel()
        var d = ProductDraft(p)
        d.name = "  "; d.carbsPerPortionG = 0
        #expect(throws: InventoryService.Failure.invalid([.nameMissing, .carbsNotPositive])) { try service.update(p, with: d) }
        #expect(p.name == "Gel")
    }

    @Test func batchExpiryPriceAndSourceCanChange() throws {
        let p = try gel(quantity: 6)
        let batch = try #require(p.batches?.first)
        let expiry = CalendarDay(year: 2027, month: 3, day: 1)
        try service.updateBatch(batch, totalPriceCents: 999, expiry: expiry,
                                purchaseDay: CalendarDay(year: 2026, month: 12, day: 1), source: " Shop ")
        #expect(batch.totalPriceCents == 999)
        #expect(batch.expiryDay == "2027-03-01")
        #expect(batch.purchaseDay == "2026-12-01")
        #expect(batch.source == "Shop")
        #expect(batch.quantityPurchased == 6)
        #expect(batch.movements?.count == 1)
        try service.updateBatch(batch, totalPriceCents: nil, expiry: nil,
                                purchaseDay: CalendarDay(year: 2026, month: 12, day: 1), source: "")
        #expect(batch.totalPriceCents == nil)
        #expect(batch.expiryDay == nil)
        #expect(batch.source == nil)
    }

    @Test func negativeBatchPriceIsRejected() throws {
        let p = try gel(quantity: 6)
        let batch = try #require(p.batches?.first)
        #expect(throws: InventoryService.Failure.invalid([.priceNegative])) {
            try service.updateBatch(batch, totalPriceCents: -1, expiry: nil,
                                    purchaseDay: CalendarDay(year: 2026, month: 12, day: 1), source: "")
        }
        #expect(batch.totalPriceCents == nil)
    }
}
