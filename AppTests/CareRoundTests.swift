import CarbStockCore
import Foundation
import SwiftData
import Testing
@testable import CarbStock

/// Regressions found in the care round of 2026-12-22.
@MainActor
@Suite struct CareRoundTests {
    let today = CalendarDay(year: 2026, month: 12, day: 22)
    let container: ModelContainer
    let context: ModelContext
    let service: InventoryService

    init() {
        container = Stores.make(inMemory: true).container
        context = container.mainContext
        let day = CalendarDay(year: 2026, month: 12, day: 22)
        service = InventoryService(context: context, today: { day })
    }

    private func gel(_ name: String = "Gel") throws -> Product {
        var d = ProductDraft()
        d.name = name; d.category = .gel; d.carbsPerPortionG = 25
        return try service.createProduct(d)
    }

    @Test func outflowCannotDriveABatchNegative() throws {
        let b = try service.addBatch(to: gel(), quantity: 3)
        #expect(throws: InventoryService.Failure.insufficientStock(shortfall: 2)) { try service.book(.consume, quantity: 5, on: b) }
        #expect(throws: InventoryService.Failure.insufficientStock(shortfall: 1)) { try service.book(.discard, quantity: 4, on: b) }
        #expect(throws: InventoryService.Failure.insufficientStock(shortfall: 1)) { try service.adjust(by: -4, on: b) }
        #expect(service.stock(of: b) == 3)
        try service.book(.consume, quantity: 3, on: b)
        #expect(service.stock(of: b) == 0)
    }

    @Test func disposingAgainAfterACorrectionBooksTheRest() throws {
        let b = try service.addBatch(to: gel(), quantity: 5, expiry: today.adding(days: -1))
        try service.dispose(b)
        try service.adjust(by: 2, on: b)
        try service.dispose(b)
        #expect(service.stock(of: b) == 0)
        try service.adjust(by: 1, on: b)
        try service.dispose(b)
        #expect(service.stock(of: b) == 0)
    }

    @Test func expiryLossUsesTheProductUnit() {
        #expect(DemandScreen.lossText(quantity: 250, unit: .gram, carbsG: 225, expiry: today).hasPrefix("250 g · 225 g Carbs"))
        #expect(DemandScreen.lossText(quantity: 4, unit: .piece, carbsG: 100, expiry: today).hasPrefix("4 Stk · 100 g Carbs"))
    }

    @Test func archivingOrRenamingAProductChangesTheReminderToken() throws {
        let p = try gel()
        let b = try service.addBatch(to: p, quantity: 3, expiry: today.adding(days: 90))
        let before = RootView.reminderToken(movementCount: 1, batches: [b])
        p.name = "Anderes Gel"
        let renamed = RootView.reminderToken(movementCount: 1, batches: [b])
        #expect(renamed != before)
        p.isArchived = true
        #expect(RootView.reminderToken(movementCount: 1, batches: [b]) != renamed)
    }

    @Test func firstBatchDetailsWithoutQuantityAreNotDroppedSilently() throws {
        var d = ProductDraft()
        d.name = "Gel"; d.carbsPerPortionG = 25
        #expect(d.problems.isEmpty)
        d.expiry = today
        #expect(d.problems == [.quantityMissing])
        d.expiry = nil; d.totalPriceCents = 500
        #expect(d.problems == [.quantityMissing])
        d.totalPriceCents = nil; d.source = "Shop"
        #expect(d.problems == [.quantityMissing])
        d.quantity = 2
        #expect(d.problems.isEmpty)
    }
}
