import Foundation

/// Amounts of the quick booking: powder moves in quarter portions, piece goods one by one.
public enum QuickBooking {
    public static func step(unit: BaseUnit, portion: Double) -> Int { 0 }
    public static func amount(portions: Double, portion: Double) -> Int { 0 }
    public static func removal(unit: BaseUnit, portion: Double, usable: Int) -> Int { 0 }
    public static func quarters(stock: Int, portion: Double) -> Int { -1 }
}

extension FEFO {
    public static func usableQuantity(productID: UUID, batches: [BatchInfo], ledger: Ledger, today: CalendarDay) -> Int { 0 }
}
