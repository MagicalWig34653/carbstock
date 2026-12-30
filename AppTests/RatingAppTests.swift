import CarbStockCore
import Foundation
import SwiftData
import Testing
@testable import CarbStock

@MainActor private var retainedContainers: [ModelContainer] = []

/// Own rating per product (card 37B71FCD): saving, editing, backup, import and merge.
@MainActor
@Suite struct RatingAppTests {
    private func make() -> (ModelContext, InventoryService, BackupService) {
        let container = Stores.make(inMemory: true).container
        retainedContainers.append(container)
        let context = container.mainContext
        return (context, InventoryService(context: context), BackupService(context: context))
    }

    private func gel(_ inventory: InventoryService, _ name: String = "Test Gel",
                     category: ProductCategory = .gel) throws -> Product {
        var draft = ProductDraft()
        draft.name = name; draft.category = category; draft.carbsPerPortionG = 25; draft.quantity = 4
        return try inventory.createProduct(draft)
    }

    @Test func aStarRatesAndTheSameStarClears() throws {
        let (_, inventory, _) = make()
        let product = try gel(inventory)
        try inventory.rate(product, tapping: 4)
        #expect(product.rating == 4)
        try inventory.rate(product, tapping: 4)
        #expect(product.rating == nil)
    }

    @Test func theNoteKeepsWhatIsTypedButNeverOnlyBlanks() throws {
        let (_, inventory, _) = make()
        let product = try gel(inventory)
        try inventory.setRatingNote("Gut am ", on: product)
        #expect(product.ratingNote == "Gut am ", "typing a space must not eat it")
        try inventory.setRatingNote("  ", on: product)
        #expect(product.ratingNote == nil)
    }

    @Test func editingAProductKeepsItsRating() throws {
        let (_, inventory, _) = make()
        let product = try gel(inventory)
        try inventory.rate(product, tapping: 3)
        try inventory.setRatingNote("ok", on: product)
        var draft = ProductDraft(product: product)
        draft.name = "Umbenannt"
        try inventory.update(product, with: draft)
        #expect(product.rating == 3 && product.ratingNote == "ok")
    }

    @Test func backupRestoresTheRatingOnAnEmptyDevice() throws {
        let (_, inventory, backup) = make()
        let product = try gel(inventory)
        try inventory.rate(product, tapping: 5)
        try inventory.setRatingNote("Liebling", on: product)
        _ = try gel(inventory, "Recovery Shake", category: .recovery)

        let (target, _, restore) = make()
        try restore.importBackup(try backup.exportData())
        let restored = try target.fetch(FetchDescriptor<Product>())
        #expect(restored.count == 2, "the category Recovery is accepted")
        let rated = restored.first { $0.name == "Test Gel" }
        #expect(rated?.rating == 5 && rated?.ratingNote == "Liebling")
    }

    @Test func mergingDuplicatesKeepsARating() throws {
        let (_, inventory, backup) = make()
        let target = try gel(inventory), source = try gel(inventory)
        try inventory.rate(source, tapping: 2)
        try inventory.setRatingNote("klebt", on: source)
        try backup.merge(source, into: target)
        #expect(target.rating == 2 && target.ratingNote == "klebt")
    }

    @Test func mergingNeverOverwritesTheRatingThatStays() throws {
        let (_, inventory, backup) = make()
        let target = try gel(inventory), source = try gel(inventory)
        try inventory.rate(target, tapping: 4)
        try inventory.rate(source, tapping: 1)
        try backup.merge(source, into: target)
        #expect(target.rating == 4)
    }
}
