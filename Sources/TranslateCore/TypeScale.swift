import CoreGraphics

/// Picks one type size for both panes, so a word fills the window and a letter
/// still fits in it.
public enum TypeScale {
    public static let steps: [CGFloat] = [56, 44, 36, 32, 29, 26, 24, 22, 20, 19, 18, 17]
    public static let empty: CGFloat = 32
    private static let smallest: CGFloat = 17

    /// - Parameters:
    ///   - characters: length of the longer of the two texts.
    ///   - limit: largest size allowed, used to stop text growing mid-edit.
    ///   - fits: whether both texts fit their panes at a size, without scrolling.
    public static func size(characters: Int, limit: CGFloat = .infinity, fits: (CGFloat) -> Bool) -> CGFloat {
        guard characters > 0 else { return empty }
        // Longer than any window shows at once; skip measuring it at every step.
        guard characters <= 1500 else { return smallest }
        let largest = min(limit, comfortable(for: characters))
        return steps.first { $0 <= largest && fits($0) } ?? smallest
    }

    private static func comfortable(for characters: Int) -> CGFloat {
        switch characters {
        case ...16: 56
        case ...30: 44
        case ...90: 32
        case ...180: 26
        default: 22
        }
    }
}
