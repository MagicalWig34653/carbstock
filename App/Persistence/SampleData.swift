#if DEBUG
import CarbStockCore
import Foundation
import SwiftData

/// Debug-only demo data (`-CarbStockSampleData`), used for screenshots.
@MainActor
enum SampleData {
    static func insert(into context: ModelContext) {
        let service = InventoryService(context: context)
        let today = CalendarDay(Date.now, in: .current)

        var gel = ProductDraft()
        gel.name = "Kurbel Gel 25"; gel.brand = "Rennschmiede"; gel.category = .gel; gel.carbsPerPortionG = 25
        gel.glucoseFructoseRatio = 0.8; gel.quantity = 12; gel.totalPriceCents = 4200; gel.expiry = today.adding(months: 8)
        if let p = try? service.createProduct(gel) {
            _ = try? service.addBatch(to: p, quantity: 6, totalPriceCents: 2100, expiry: today.adding(days: 40), source: "Black Friday")
        }

        var powder = ProductDraft()
        powder.name = "Anstieg Mix"; powder.brand = "Windschatten"; powder.category = .drink; powder.baseUnit = .gram
        powder.portionAmount = 40; powder.carbsPerPortionG = 36; powder.quantity = 1000; powder.totalPriceCents = 2500
        powder.expiry = today.adding(months: 4)
        _ = try? service.createProduct(powder)

        var bar = ProductDraft()
        bar.name = "Riegel Salz"; bar.category = .bar; bar.carbsPerPortionG = 30; bar.quantity = 5
        _ = try? service.createProduct(bar)

        // Flavours of one product and one brand in two spellings (`-CarbStockSampleVarieties`, grouped inventory).
        if ProcessInfo.processInfo.arguments.contains("-CarbStockSampleVarieties") {
            for (flavor, brand, count, days) in [("Erdbeere", "Rennschmiede", 3, 210), ("Pfirsich", "RENNSCHMIEDE", 12, 45),
                                                 ("Waldfrucht", "Rennschmiede", 7, 400)] {
                var variety = ProductDraft()
                variety.name = "Sprint Gel 45"; variety.brand = brand; variety.flavor = flavor; variety.category = .gel
                variety.carbsPerPortionG = 45; variety.quantity = count; variety.expiry = today.adding(days: days)
                _ = try? service.createProduct(variety)
            }
            var drink = ProductDraft()
            drink.name = "Anstieg Mix 45"; drink.brand = "Windschatten"; drink.flavor = "Zitrone"; drink.category = .drink
            drink.baseUnit = .gram; drink.portionAmount = 52; drink.carbsPerPortionG = 45; drink.quantity = 1350
            drink.expiry = today.adding(months: 14)
            _ = try? service.createProduct(drink)
        }

        // Every shape with its two colours (`-CarbStockSamplePacks`, review pictures).
        if ProcessInfo.processInfo.arguments.contains("-CarbStockSamplePacks") {
            var jelly = ProductDraft()
            jelly.name = "Fruit Jelly"; jelly.category = .jelly; jelly.carbsPerPortionG = 22; jelly.quantity = 8
            jelly.packColor = .picked(.hue(.white)); jelly.flavorColor = .picked(.hue(.strawberry))
            _ = try? service.createProduct(jelly)
            var mix = ProductDraft()
            mix.name = "Eigene Mischung"; mix.category = .homemade; mix.carbsPerPortionG = 60; mix.quantity = 3
            mix.packColor = .picked(.custom(0x0F8B8D))
            _ = try? service.createProduct(mix)
            insertCapsule(into: context)
            for product in (try? context.fetch(FetchDescriptor<Product>())) ?? [] {
                switch product.name {
                case "Kurbel Gel 25": (product.packColor, product.flavorColor) = ("black", "orange")
                case "Anstieg Mix": (product.packColor, product.flavorColor) = ("navy", "yellow")
                case "Riegel Salz": (product.packColor, product.flavorColor) = ("white", "caramel")
                default: break
                }
            }
            try? context.save()
        }

        // Training: Wochenvorlage (Di Schwelle, Do Z2, So Longride) und eine Einzel-Session.
        let training = TrainingService(context: context)
        for (weekday, type, minutes) in [(1, SessionType.threshold, 90), (3, .z2, 120), (6, .long, 240)] {
            var t = TemplateDraft(weekdayIndex: weekday, validFrom: today)
            t.type = type; t.durationMinutes = minutes
            _ = try? training.addTemplateEntry(t)
        }
        var s = SessionDraft(day: today.adding(days: 2)); s.type = .vo2; s.durationMinutes = 75; s.title = "Intervalle"
        _ = try? training.addSession(s)

        // One imported ride (`-CarbStockSampleRide`), so "Fahrten" has something to show without Health.
        if ProcessInfo.processInfo.arguments.contains("-CarbStockSampleRide") {
            _ = try? ActivityService(context: context).store([
                ExternalActivity(source: .health, externalID: "sample-ride", start: Date.now.addingTimeInterval(-86_400),
                                 movingSeconds: 5400, elapsedSeconds: 5400, sport: .cycling, title: "Feierabendrunde")
            ])
        }
        insertShopping(into: context, environment: ProcessInfo.processInfo.environment)
    }

    /// The salt capsule, also alone in an otherwise empty inventory (`-CarbStockSampleCapsule`, UI tests).
    static func insertCapsule(into context: ModelContext) {
        var capsule = ProductDraft()
        capsule.name = "Salzkapsel"; capsule.category = .supplement; capsule.carbsPerPortionG = 0
        capsule.sodiumPerPortionMg = 215; capsule.quantity = 30
        _ = try? InventoryService(context: context).createProduct(capsule)
    }

    /// Starting points for UI tests, so they do not type their data first. Names are separated by ";".
    /// `CarbStockSampleEntries`: shopping list, 3 pieces each. `CarbStockSampleOffers`: offers saved in the history, of the
    /// product with that name or of a new one. `CarbStockSamplePackList`: title of a packing list with the first item ticked.
    private static func insertShopping(into context: ModelContext, environment: [String: String]) {
        func names(_ key: String) -> [String] { (environment[key] ?? "").split(separator: ";").map(String.init) }
        let purchases = PurchaseService(context: context)
        for name in names("CarbStockSampleEntries") {
            _ = try? purchases.addManually(ShoppingEntryDraft(freeText: name, quantity: 3))
        }
        for name in names("CarbStockSampleOffers") {
            var offer = OfferDraft()
            offer.existingProductID = purchases.products().first { $0.name == name }?.id
            offer.newProduct.name = name; offer.newProduct.carbsPerPortionG = 25
            offer.quantity = 20; offer.priceEuro = 30
            _ = try? purchases.saveEvaluation(purchases.assess(offer))
        }
        if let title = environment["CarbStockSamplePackList"] {
            let packing = PackService(context: context)
            if let list = try? packing.create(PackListDraft(title: title, demandG: 90)), let item = packing.items(of: list).first {
                _ = try? packing.setPacked(true, item: item)
            }
        }
    }
}
#endif
