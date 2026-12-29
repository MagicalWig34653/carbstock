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

        let span = plan.durationMinutes - 2 * marginMinutes
        let slots = plan.minGapMinutes > 0 ? max(0, span / plan.minGapMinutes) : span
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
        let items = chosen.enumerated().map { index, product in
            var minute = marginMinutes + Int((part * (Double(index) + 0.5)).rounded())
            if let pause = pauses.min(by: { abs($0 - minute) < abs($1 - minute) }), abs(pause - minute) <= pauseReachMinutes {
                minute = pause
            } else if let range = avoid.first(where: { $0.contains(minute) }) {
                // Before or after it, whichever is nearer.
                minute = minute - range.lowerBound <= range.upperBound - minute ? range.lowerBound - 1 : range.upperBound + 1
            }
            return PlanItem(anchor: PlanAnchor(minute: minute), product: product)
        }
        return Result(items: (pinned + items).sorted { $0.anchor.minute < $1.anchor.minute },
                      missingCarbsG: max(0, open))
    }
}
