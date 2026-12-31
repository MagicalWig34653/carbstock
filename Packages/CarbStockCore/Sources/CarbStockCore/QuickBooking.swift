import Foundation

/// Amounts of the quick booking: powder moves in quarter portions, piece goods one by one. Whole base units only.
public enum QuickBooking {
    /// What one tap on plus or minus moves.
    public static func step(unit: BaseUnit, portion: Double) -> Int {
        unit == .gram ? amount(portions: 0.25, portion: portion) : 1
    }

    /// Grams of `portions` portions, rounded, never less than 1 g.
    public static func amount(portions: Double, portion: Double) -> Int {
        max(1, Int((portions * portion).rounded()))
    }

    /// What minus takes out: one step, or the rest when less than a step is usable.
    public static func removal(unit: BaseUnit, portion: Double, usable: Int) -> Int {
        max(0, min(step(unit: unit, portion: portion), usable))
    }

    /// The stock as quarter portions, rounded.
    public static func quarters(stock: Int, portion: Double) -> Int {
        guard stock > 0, portion > 0 else { return 0 }
        return Int((Double(stock) / portion * 4).rounded())
    }
}

extension FEFO {
    /// What `allocate` can serve: stock of the batches that are neither archived nor expired.
    public static func usableQuantity(productID: UUID, batches: [BatchInfo], ledger: Ledger, today: CalendarDay) -> Int {
        allocate(quantity: .max, productID: productID, batches: batches, ledger: ledger, today: today,
                 occurredAt: .distantPast).allocatedQuantity
    }
}
