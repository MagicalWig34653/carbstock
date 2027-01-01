import CarbStockCore
import Foundation
import SwiftData
import Testing
@testable import CarbStock

/// Quick booking of powder and the grouped inventory.
@MainActor
@Suite struct QuickBookingAppTests {
    let container: ModelContainer // keep alive: the context does not retain it
    let service: InventoryService

    init() {
        container = Stores.make(inMemory: true).container
        let day = CalendarDay(year: 2026, month: 12, day: 30)
        service = InventoryService(context: container.mainContext, today: { day })
    }

    private func powder(_ quantity: Int, portion: Double = 33) throws -> Product {
        var d = ProductDraft()
        d.name = "Drink"; d.category = .drink; d.baseUnit = .gram
        d.portionAmount = portion; d.carbsPerPortionG = 30; d.quantity = quantity
        return try service.createProduct(d)
    }

    @Test func plusAndMinusMoveAQuarterPortion() throws {
        let p = try powder(100)
        try service.quickBook(-1, on: p)
        #expect(service.stock(of: p) == 92)
        try service.quickBook(+1, on: p)
        #expect(service.stock(of: p) == 100)
    }

    @Test func minusTakesTheRestAndThenNothing() throws {
        let p = try powder(5)
        try service.quickBook(-1, on: p)
        #expect(service.stock(of: p) == 0)
        #expect(throws: InventoryService.Failure.self) { try service.quickBook(-1, on: p) }
        #expect(service.stock(of: p) == 0)
    }

    @Test func minusSpansTwoBatchesByBestBefore() throws {
        let p = try powder(0)
        let late = try service.addBatch(to: p, quantity: 100, expiry: CalendarDay(year: 2027, month: 9, day: 1))
        let soon = try service.addBatch(to: p, quantity: 5, expiry: CalendarDay(year: 2027, month: 3, day: 1))
        try service.quickBook(-1, on: p)
        #expect(service.stock(of: soon) == 0)
        #expect(service.stock(of: late) == 97)
    }

    @Test func chosenAmountGoesInAndOutAndNeverBelowTheUsableStock() throws {
        let p = try powder(20)
        try service.addBatch(to: p, quantity: 50, expiry: CalendarDay(year: 2026, month: 1, day: 1))
        #expect(service.usableStock(of: p) == 20)
        #expect(throws: InventoryService.Failure.insufficientStock(shortfall: 1)) { try service.move(-21, of: p) }
        #expect(service.stock(of: p) == 70)
        try service.move(-20, of: p)
        try service.move(33, of: p)
        #expect(service.stock(of: p) == 83)
    }

    // MARK: Groups

    private func row(_ name: String, brand: String? = nil, category: ProductCategory = .gel) -> ProductSummary {
        ProductSummary(id: UUID(), name: name, brand: brand, category: category, baseUnit: .piece,
                       isArchived: false, stock: 1, carbsTotalG: 25)
    }

    @Test func groupsByKindInTheOrderOfTheCategories() {
        let groups = InventoryGrouping.category.groups([row("B", category: .bar), row("A"), row("C")])
        #expect(groups.map(\.title) == ["Gel", "Riegel"])
        #expect(groups[0].rows.map(\.name) == ["A", "C"])
        #expect(groups[0].subtitle == "2 Produkte · 50 g Carbs")
    }

    @Test func groupsIgnoreUpperAndLowerCase() {
        let rows = [row("VOLT Gel", brand: "Nabenwerk"), row("volt gel", brand: "NABENWERK "), row("Solo")]
        let brands = InventoryGrouping.brand.groups(rows)
        #expect(brands.map(\.title) == ["Nabenwerk", "Ohne Marke"])
        #expect(brands[0].rows.count == 2)
        let products = InventoryGrouping.product.groups(rows)
        #expect(products.map(\.title) == ["VOLT Gel", "Solo"])
        #expect(products[0].subtitle == "2 Sorten · 50 g Carbs")
    }

    @Test func noGroupingIsOneGroupWithoutTitle() {
        let groups = InventoryGrouping.none.groups([row("B"), row("A")])
        #expect(groups.count == 1)
        #expect(groups[0].title == nil)
        #expect(InventoryGrouping.none.groups([]).isEmpty)
    }

    @Test(arguments: [(0, "0 Portionen"), (1, "¼ Portion"), (4, "1 Portion"), (6, "1½ Portionen"), (109, "27¼ Portionen")])
    func portionsInStockAsText(quarters: Int, text: String) {
        #expect(Fmt.portions(quarters: quarters) == text)
    }
}
