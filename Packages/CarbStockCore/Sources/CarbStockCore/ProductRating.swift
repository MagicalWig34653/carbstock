import Foundation

/// The own rating of a product. It normalises what is stored or imported: only 1 to 5 stars, no blank note.
public struct ProductRating: Hashable, Sendable {
    public static let range = 1...5
    public var stars: Int?
    public var note: String?

    public init(stars: Int?, note: String?) {
        self.stars = stars.flatMap { Self.range.contains($0) ? $0 : nil }
        let trimmed = note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.note = trimmed.isEmpty ? nil : trimmed
    }

    /// Tapping the chosen star again clears the rating.
    public static func tapping(_ star: Int, current: Int?) -> Int? { star == current ? nil : star }

    /// Merging duplicate products: what this one has stays, only gaps are filled from `other`.
    public func filledUp(from other: ProductRating) -> ProductRating {
        ProductRating(stars: stars ?? other.stars, note: note ?? other.note)
    }
}
