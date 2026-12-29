import Foundation

/// Automatic suggestion (docs/konzept-karoo.md section 5): amount, evenly spread places, products from stock by
/// preference and then expiry. With a route, items move out of descents and steep parts and into close pauses.
public enum FuelSuggestion {
    /// Nothing in the first and last minutes of the ride.
    public static let marginMinutes = 20
    /// A pause this close pulls an item in.
    public static let pauseReachMinutes = 15
    /// From this climb per kilometre on, a ride without a route counts as hilly.
    public static let hillyMetersPerKm = 10.0

    public struct Stock: Sendable {
        public var product: PlanProduct
        public var portions: Int
        public var expiry: CalendarDay?

        public init(product: PlanProduct, portions: Int, expiry: CalendarDay? = nil) {
            self.product = product; self.portions = portions; self.expiry = expiry
        }
    }

    public struct Preference: Sendable {
        /// `ProductCategory` raw value liked on flat ground and before a climb.
        public var flat: String?
        public var beforeClimb: String?

        public init(flat: String? = nil, beforeClimb: String? = nil) {
            self.flat = flat; self.beforeClimb = beforeClimb
        }
    }

    public struct Result: Equatable, Sendable {
        public var items: [PlanItem]
        /// Carbs the stock or the gaps cannot cover.
        public var missingCarbsG: Double
    }

    /// - Parameters:
    ///   - plan: duration, hourly target, bottles, minimum gap and elevation are read; pinned items stay.
    ///   - avoid: riding minutes of descents and steep climbs (only with a route).
    ///   - pauses: riding minutes of planned pauses (only with a route).
    public static func suggest(for plan: FuelPlan, stock: [Stock], preference: Preference = Preference(),
                               avoid: [ClosedRange<Int>] = [], pauses: [Int] = []) -> Result {
        let pinned = plan.items.filter { $0.isPinned && $0.kind == .eat }
        let wanted = plan.carbsPerHourG * Double(plan.durationMinutes) / 60
            - plan.bottles.reduce(0) { $0 + $1.carbsG } - pinned.reduce(0) { $0 + plan.carbsG(of: $1) }

        let hilly: Bool = if let gain = plan.elevationGainMeters, let distance = plan.distanceMeters, distance > 0 {
            gain / (distance / 1000) >= hillyMetersPerKm
        } else {
            false
        }
        let liked = hilly && !plan.builtWithRoute ? preference.beforeClimb : preference.flat
        // Preference first, then first expired first out; unknown expiry last.
        let ordered = stock.filter { $0.portions > 0 && $0.product.carbsG > 0 }.sorted { a, b in
            let (x, y) = (a.product.category == liked, b.product.category == liked)
            if x != y { return x }
            switch (a.expiry, b.expiry) {
            case let (l?, r?) where l != r: return l < r
            case (_?, nil): return true
            case (nil, _?): return false
            default: return a.product.name < b.product.name
            }
        }

        let span = max(0, plan.durationMinutes - 2 * marginMinutes)
        // Pinned items inside the ride take their places.
        let window = marginMinutes...max(marginMinutes, plan.durationMinutes - marginMinutes)
        let occupied = pinned.filter { window.contains($0.anchor.minute) }.count
        let slots = max(0, (plan.minGapMinutes > 0 ? span / plan.minGapMinutes : span) - occupied)
        var chosen: [PlanProduct] = []
        var open = wanted
        for entry in ordered {
            var left = entry.portions
            // Another portion as long as at least half of it is still wanted.
            while left > 0, chosen.count < slots, open >= entry.product.carbsG / 2 {
                chosen.append(entry.product)
                open -= entry.product.carbsG
                left -= 1
            }
        }

        let part = chosen.isEmpty ? 0 : Double(span) / Double(chosen.count)
        var taken = pinned.map(\.anchor.minute)
        var items: [PlanItem] = []
        for (index, product) in chosen.enumerated() {
            let even = marginMinutes + Int((part * (Double(index) + 0.5)).rounded())
            let pause = pauses.filter { abs($0 - even) <= pauseReachMinutes }.min { abs($0 - even) < abs($1 - even) }
            let target = pause ?? even
            // The nearest minute that is inside the ride, not on rough ground (a pause is always fine) and far enough
            // from every other item; before wins over after.
            let free = window.filter { minute in
                (minute == pause || !avoid.contains { $0.contains(minute) })
                    && taken.allSatisfy { abs($0 - minute) >= plan.minGapMinutes }
            }
            guard let minute = free.min(by: { (abs($0 - target), $0) < (abs($1 - target), $1) }) else {
                open += product.carbsG
                continue
            }
            taken.append(minute)
            items.append(PlanItem(anchor: PlanAnchor(minute: minute), product: product))
        }
        return Result(items: (pinned + items).sorted { $0.anchor.minute < $1.anchor.minute },
                      missingCarbsG: max(0, open))
    }
}
