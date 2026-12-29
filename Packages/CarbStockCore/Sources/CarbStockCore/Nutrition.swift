import Foundation

/// Which nutrition values make a product (docs/konzept-karoo.md 3.1).
public enum Nutrition {
    /// Carbohydrates must be entered. 0 g is only a product if it brings sodium. Unknown sodium stays `nil`.
    /// Recovery and supplements are products with 0 g carbohydrates even without sodium.
    public static func isUsable(carbs: Double?, sodium: Double?, category: ProductCategory? = nil) -> Bool {
        if let sodium, !(sodium.isFinite && sodium >= 0) { return false }
        guard let carbs, carbs.isFinite else { return false }
        return carbs > 0 || (carbs == 0 && ((sodium ?? 0) > 0 || category?.countsAsFuel == false))
    }
}

/// The marks a pack carries; the text always stands next to them.
public enum ProductMark: CaseIterable, Hashable, Sendable {
    case caffeine
    /// Sodium is known to be 0.
    case noElectrolytes
    case bicarbonate
    /// A product without carbohydrates that is taken for its sodium (salt capsule, tablet).
    case electrolytes

    public static func of(_ product: ProductInfo) -> [ProductMark] {
        var marks: [ProductMark] = []
        if product.hasCaffeine { marks.append(.caffeine) }
        if product.sodiumPerPortionMg == 0 { marks.append(.noElectrolytes) }
        if product.hasBicarbonate {
            marks.append(.bicarbonate)
        } else if product.carbsPerPortionG == 0, (product.sodiumPerPortionMg ?? 0) > 0 {
            marks.append(.electrolytes)
        }
        return marks
    }
}
