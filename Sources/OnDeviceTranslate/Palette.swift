import AppKit
import SwiftUI
import TranslateCore

/// Each language has one ink. The translation, the caret, the progress light
/// and the target switch all use the ink of the language being translated into,
/// so the direction is visible without reading a label.
enum Palette {
    static func ink(_ language: TranslationLanguage) -> NSColor {
        switch language {
        case .dutch: dutch
        case .english: english
        case .turkish: turkish
        }
    }

    /// Text on a surface filled with an ink.
    static let onInk = dynamic(light: 0xFFFFFF, dark: 0x15161A, highContrast: .textBackgroundColor)
    static let paper = dynamic(light: 0xFFFFFF, dark: 0x1C1D20, highContrast: .textBackgroundColor)
    static let track = dynamic(light: 0xECEEF0, dark: 0x2B2D31, highContrast: .unemphasizedSelectedContentBackgroundColor)
    static let thumb = dynamic(light: 0xFFFFFF, dark: 0x54575E, highContrast: .controlBackgroundColor)
    /// Quiet labels and placeholders. Darker than `secondaryLabelColor`, which
    /// falls short of 4.5:1 on the track.
    static let quiet = dynamic(light: 0x62666E, dark: 0xA3A7AF, highContrast: .labelColor)

    private static let dutch = dynamic(light: 0xBD4504, dark: 0xFF9A5F, highContrast: .labelColor)
    private static let english = dynamic(light: 0x2740C9, dark: 0x97ABFF, highContrast: .labelColor)
    private static let turkish = dynamic(light: 0x08706D, dark: 0x52D3C7, highContrast: .labelColor)

    /// Increase Contrast replaces the palette with the system's own colors.
    private static func dynamic(light: Int, dark: Int, highContrast: NSColor) -> NSColor {
        NSColor(name: nil) { appearance in
            // The flag, not the high-contrast appearance names: those resolve to
            // plain light or dark when the app pins its own appearance.
            if NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast { return highContrast }
            return NSColor(rgb: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
        }
    }
}

private extension NSColor {
    convenience init(rgb: Int) {
        self.init(
            srgbRed: CGFloat(rgb >> 16 & 0xFF) / 255,
            green: CGFloat(rgb >> 8 & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1
        )
    }
}

extension TranslationLanguage {
    var nativeName: String {
        switch self {
        case .dutch: "Nederlands"
        case .english: "English"
        case .turkish: "Türkçe"
        }
    }

    /// The same phrase in each language, so an empty window already reads as a
    /// text and its translation.
    var placeholder: String {
        switch self {
        case .dutch: "Typ of plak tekst"
        case .english: "Type or paste text"
        case .turkish: "Metin yazın veya yapıştırın"
        }
    }

    /// Number key that selects the language: ⌘ for the target, ⌥⌘ for the source.
    var key: Character {
        switch self {
        case .dutch: "1"
        case .english: "2"
        case .turkish: "3"
        }
    }
}
