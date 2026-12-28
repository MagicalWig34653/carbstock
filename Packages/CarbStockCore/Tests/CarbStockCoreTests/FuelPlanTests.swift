import Foundation
import Testing
@testable import CarbStockCore

private struct Cases: Decodable {
    struct TargetActual: Decodable {
        var id: String, atMinute: Int, planned: [Double], drinkMomentsG: [Double], confirmed: [Double]
        var drinksConfirmed: Int, extra: [Double], target: Double, actual: Double
    }
    struct Bottle: Decodable {
        struct Step: Decodable {
            var sips: Int?, level: Double?, refillPortions: Double?, refillCarbsPerPortionG: Double?
            var drunkG: Double, contentG: Double?, perSipG: Double?
        }
        var id: String, volumeMl: Double, portions: Double, carbsPerPortionG: Double, sipMl: Double
        var steps: [Step], contentG: Double, perSipG: Double
    }
    struct Delay: Decodable {
        struct Item: Decodable { var name: String, minute: Int }
        struct Case: Decodable { var id: String, mode: DelayMode, due: [Int] }
        var planned: [Item], firstEatenAt: Int, minGapMinutes: Int, cases: [Case]
    }
    struct SaltCase: Decodable {
        var targetPerHourMg: Double, plannedPerHourMg: Double, durationMinutes: Int, missingMg: Double, saltG: Double
    }
    struct Bicarbonate: Decodable { var grams: Double, sodiumMg: Double }
    struct Suggestion: Decodable {
        var id: String, distanceMeters: Double?, elevationGainMeters: Double?, durationMinutes: Int, carbsPerHourG: Double
        var bottleCarbsG: [Double], minutes: [Int], category: String?, totalG: Double, missingG: Double
    }
    var targetActual: [TargetActual], bottles: [Bottle], delay: Delay, salt: SaltCase, bicarbonate: Bicarbonate
    var suggestion: [Suggestion]

    static func load() throws -> Cases {
        try JSONDecoder().decode(Cases.self, from: Data(contentsOf: URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().appendingPathComponent("Fixtures/fuel-plan-cases.json")))
    }
}

private func product(_ carbs: Double, sodium: Double? = 0, category: ProductCategory = .gel, bicarbonate: Bool = false,
                     name: String = "Sample") -> PlanProduct {
    PlanProduct(name: name, category: category.rawValue, hasBicarbonate: bicarbonate, carbsG: carbs, sodiumMg: sodium)
}

private func close(_ a: Double, _ b: Double, _ tolerance: Double = 0.001) -> Bool { abs(a - b) <= tolerance }

@Suite struct FuelPlanTests {
    @Test func targetAndActual() throws {
        for c in try Cases.load().targetActual {
            // A bottle whose single sip is one drink moment of 10 g.
            let bottle = PlanBottle(volumeMl: 600, ingredients: [BottleIngredient(product(200), portions: 1)])
            var items = c.planned.map { PlanItem(anchor: PlanAnchor(minute: 45), product: product($0)) }
            items += c.drinkMomentsG.indices.map {
                PlanItem(kind: .drink, anchor: PlanAnchor(minute: 15 * ($0 + 1)), bottleID: bottle.id, sips: 1)
            }
            // Not due yet.
            items.append(PlanItem(anchor: PlanAnchor(minute: c.atMinute + 1), product: product(40)))
            let plan = FuelPlan(title: c.id, durationMinutes: 180, carbsPerHourG: 70, items: items, bottles: [bottle])

            var log = c.confirmed.map { RideLogEntry(kind: .eaten, minute: 50, product: product($0)) }
            log += c.extra.map { RideLogEntry(kind: .eaten, minute: 50, product: product($0)) }
            log += (0..<c.drinksConfirmed).map { RideLogEntry(kind: .sips, minute: 15 * ($0 + 1), bottleID: bottle.id, sips: 1) }
            #expect(close(plan.targetCarbsG(atMinute: c.atMinute), c.target), "\(c.id) target")
            #expect(close(plan.actual(log).carbsG, c.actual), "\(c.id) actual")
        }
    }

    @Test func retractedEntriesDoNotCount() {
        let plan = FuelPlan(title: "r", durationMinutes: 60, carbsPerHourG: 60)
        let eaten = RideLogEntry(kind: .eaten, minute: 10, product: product(40))
        let undo = RideLogEntry(kind: .retracted, minute: 11, retracts: eaten.id)
        #expect(plan.actual([eaten, undo]).carbsG == 0)
    }

    @Test func bottles() throws {
        for c in try Cases.load().bottles {
            let bottle = PlanBottle(volumeMl: c.volumeMl,
                                    ingredients: [BottleIngredient(product(c.carbsPerPortionG), portions: c.portions)])
            #expect(close(bottle.carbsG, c.contentG), "\(c.id) content")
            #expect(close(bottle.carbsPerSipG(sipMl: c.sipMl), c.perSipG), "\(c.id) per sip")
            var state = BottleState(bottle)
            for step in c.steps {
                if let sips = step.sips { state.drink(sips: sips, sipMl: c.sipMl) }
                if let level = step.level { state.level(level) }
                if let portions = step.refillPortions, let each = step.refillCarbsPerPortionG {
                    state.refill([BottleIngredient(product(each), portions: portions)])
                }
                #expect(close(state.drunkCarbsG, step.drunkG), "\(c.id) drunk \(state.drunkCarbsG)")
                if let content = step.contentG { #expect(close(state.remainingCarbsG, content), "\(c.id) rest") }
                if let perSip = step.perSipG {
                    #expect(close(state.remainingCarbsG * c.sipMl / state.volumeMl, perSip), "\(c.id) per sip after")
                }
            }
        }
    }

    @Test func refillKeepsSipsBeforeIt() {
        var state = BottleState(PlanBottle(volumeMl: 500, ingredients: [BottleIngredient(product(50), portions: 1)]))
        state.drink(sips: 5, sipMl: 50)
        state.refill()
        #expect(close(state.drunkCarbsG, 25))
        #expect(close(state.remainingCarbsG, 25))
        #expect(state.remainingMl == 500)
    }

    @Test func drinkMomentsEmptyTheBottlesEvenly() {
        let full = PlanBottle(volumeMl: 750, ingredients: [BottleIngredient(product(80), portions: 1)])
        let water = PlanBottle(volumeMl: 500)
        let second = PlanBottle(volumeMl: 750, ingredients: full.ingredients)
        let plan = FuelPlan(title: "d", durationMinutes: 240, carbsPerHourG: 80, bottles: [full, water, second])
        let moments = plan.drinkMoments()
        #expect(moments.reduce(0) { $0 + ($1.sips ?? 0) } == 50)
        #expect(moments.allSatisfy { $0.anchor.minute % 15 == 0 && $0.anchor.minute < 240 && $0.bottleID != water.id })
        #expect(close(moments.reduce(0) { $0 + plan.carbsG(of: $1) }, 160, 0.001))
    }

    @Test func delay() throws {
        let d = try Cases.load().delay
        let items = d.planned.map { PlanItem(anchor: PlanAnchor(minute: $0.minute), product: product(40, name: $0.name)) }
        for c in d.cases {
            let plan = FuelPlan(title: c.id, durationMinutes: 240, carbsPerHourG: 60, delayMode: c.mode,
                                minGapMinutes: d.minGapMinutes, items: items)
            let due = plan.dueMinutes(eaten: [items[0].id: d.firstEatenAt])
            #expect([due[items[1].id], due[items[2].id]] == c.due.map(Optional.some), "\(c.id)")
            #expect(due[items[0].id] == nil)
        }
    }

    @Test func saltAndBicarbonate() throws {
        let cases = try Cases.load()
        let s = cases.salt
        let missing = Salt.shortfallMg(targetPerHourMg: s.targetPerHourMg, durationMinutes: s.durationMinutes,
                                       plannedMg: s.plannedPerHourMg * Double(s.durationMinutes) / 60)
        #expect(close(missing, s.missingMg))
        #expect(close(Salt.saltG(sodiumMg: missing), s.saltG, 0.05))
        #expect(close(Salt.sodiumMg(saltG: 1), 390, 5))
        #expect(close(Salt.sodiumMg(bicarbonateG: cases.bicarbonate.grams), cases.bicarbonate.sodiumMg, 5))
    }

    @Test func sodiumKeepsBicarbonateApartAndNamesUnknown() {
        let items = [product(40, sodium: 280), product(30, sodium: nil, name: "Bar"),
                     product(0, sodium: 5470, category: .supplement, bicarbonate: true)]
            .map { PlanItem(anchor: PlanAnchor(minute: 30), product: $0) }
        let total = FuelPlan(title: "s", durationMinutes: 60, carbsPerHourG: 70, items: items).sodium
        #expect(total.mg == 280)
        #expect(total.bicarbonateMg == 5470)
        #expect(total.unknown == ["Bar"])
        #expect(total.isAtLeast)
    }

    @Test func suggestion() throws {
        for c in try Cases.load().suggestion {
            let plan = FuelPlan(title: c.id, durationMinutes: c.durationMinutes, distanceMeters: c.distanceMeters,
                                elevationGainMeters: c.elevationGainMeters, carbsPerHourG: c.carbsPerHourG,
                                bottles: c.bottleCarbsG.map {
                                    PlanBottle(volumeMl: 750, ingredients: [BottleIngredient(product($0), portions: 1)])
                                })
            let stock = [FuelSuggestion.Stock(product: product(40, category: .gel, name: "Gel"), portions: 10),
                         FuelSuggestion.Stock(product: product(40, category: .bar, name: "Riegel"), portions: 10)]
            let result = FuelSuggestion.suggest(for: plan, stock: stock,
                                                preference: .init(flat: "bar", beforeClimb: "gel"))
            #expect(result.items.map(\.anchor.minute) == c.minutes, "\(c.id)")
            #expect(close(result.items.reduce(0) { $0 + plan.carbsG(of: $1) }, c.totalG), "\(c.id)")
            #expect(result.missingCarbsG == c.missingG, "\(c.id)")
            if let category = c.category { #expect(result.items.allSatisfy { $0.product?.category == category }, "\(c.id)") }
        }
    }

    @Test func suggestionTakesEarliestExpiryAndReportsWhatIsMissing() {
        let plan = FuelPlan(title: "f", durationMinutes: 180, carbsPerHourG: 60)
        let late = FuelSuggestion.Stock(product: product(40, name: "A"), portions: 1,
                                        expiry: CalendarDay(year: 2027, month: 5, day: 1))
        let soon = FuelSuggestion.Stock(product: product(40, name: "B"), portions: 1,
                                        expiry: CalendarDay(year: 2027, month: 1, day: 1))
        let result = FuelSuggestion.suggest(for: plan, stock: [late, soon])
        #expect(result.items.compactMap(\.product?.name) == ["B", "A"])
        #expect(result.missingCarbsG == 100)
    }

    @Test func suggestionKeepsPinnedItemsAndMovesOutOfDescentsIntoPauses() {
        let pinned = PlanItem(anchor: PlanAnchor(minute: 30), product: product(40), isPinned: true)
        let plan = FuelPlan(title: "r", durationMinutes: 240, builtWithRoute: true, carbsPerHourG: 40, items: [pinned])
        let result = FuelSuggestion.suggest(for: plan, stock: [.init(product: product(40), portions: 10)],
                                            avoid: [40...50], pauses: [150])
        // Three new ones at 53, 120 and 187 without route knowledge.
        #expect(result.items.count == 4)
        #expect(result.items.contains(pinned))
        #expect(result.items.map(\.anchor.minute) == [30, 53, 120, 187])
        let moved = FuelSuggestion.suggest(for: plan, stock: [.init(product: product(40), portions: 10)],
                                           avoid: [50...60], pauses: [130])
        #expect(moved.items.map(\.anchor.minute) == [30, 49, 130, 187])
    }

    @Test func planFormatRoundTripAndUnknownVersion() throws {
        let data = try Data(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/fuel-plan-v1.json"))
        let plan = try FuelPlan.decode(data)
        #expect(plan.items.count == 2 && plan.bottles.count == 1 && plan.delayMode == .protectGap)
        #expect(plan.items.first?.product?.sodiumMg == 215)
        #expect(plan.items.last?.product?.sodiumMg == nil)
        #expect(try FuelPlan.decode(plan.encoded()) == plan)
        var future = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        future["formatVersion"] = 2
        #expect(throws: FuelPlan.FormatError.unknownVersion(2)) {
            try FuelPlan.decode(JSONSerialization.data(withJSONObject: future))
        }
    }
}
