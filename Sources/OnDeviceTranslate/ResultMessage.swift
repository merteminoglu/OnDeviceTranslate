import AppKit
import SwiftUI
import TranslateCore

/// Glass for ordinary controls, solid ink for the one that matters. Tinted
/// glass would do for both, but it turns gray in an inactive window and takes
/// the label's contrast with it.
struct ControlSurface: ViewModifier {
    var fill: NSColor?

    func body(content: Content) -> some View {
        if let fill {
            content.background(Color(nsColor: fill), in: Capsule())
        } else {
            content.glassEffect(.regular.interactive(), in: Capsule())
        }
    }
}

/// Explains, in the translation pane, why there is no translation. The source
/// text stays visible and editable above it.
struct ResultMessage: View {
    enum Reason: Equatable {
        case missingPacks([TranslationLanguage])
        case unsupported
        case failed
    }

    var reason: Reason
    var direction: TranslationDirection
    var hasText: Bool
    var retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.system(size: 22, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Text(detail)
                .font(.system(size: 13))
                .lineSpacing(2)
                .foregroundStyle(Color(nsColor: Palette.quiet))
                .frame(maxWidth: 380, alignment: .leading)
            HStack(spacing: 8) {
                switch reason {
                case .missingPacks:
                    button("Open System Settings", isPrimary: true, action: openSettings)
                    button("Check Again", isPrimary: false, action: retry)
                case .unsupported:
                    button("Check Again", isPrimary: true, action: retry)
                case .failed:
                    button("Try Again", isPrimary: true, action: retry)
                }
            }
            .padding(.top, 9)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var title: String {
        switch reason {
        case .missingPacks(let missing) where missing.count == 1: "\(missing[0].name) isn’t on this Mac yet"
        case .missingPacks: "\(direction.sourceName) and \(direction.targetName) aren’t ready yet"
        case .unsupported: "This Mac can’t translate \(direction.sourceName) to \(direction.targetName)"
        case .failed: "The translation didn’t finish"
        }
    }

    private var detail: String {
        switch reason {
        case .missingPacks(let missing):
            (missing.count == 1 ? "Download it once" : "At least one language pack is missing. Download it once")
                + " in System Settings, under General → Language & Region → Translation Languages. "
                + (hasText ? "Your text stays here and is translated when you come back." : "Then come back here. This app itself never goes online.")
        case .unsupported: "Choose another language, or check again after updating macOS."
        case .failed: "Your text is still here."
        }
    }

    private func button(_ title: String, isPrimary: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isPrimary ? Color(nsColor: Palette.onInk) : .primary)
                .padding(.horizontal, 15)
                .frame(height: 32)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .modifier(ControlSurface(fill: isPrimary ? Palette.ink(direction.targetLanguage) : nil))
    }

    private func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Localization-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }
}
