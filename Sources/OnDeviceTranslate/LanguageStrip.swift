import SwiftUI
import TranslateCore

/// The only control strip: source language, swap, target language. It sits on
/// the seam between the panes, or in the title bar when they are side by side.
struct LanguageStrip: View {
    var direction: TranslationDirection
    var missing: Set<TranslationLanguage>
    var showsKeys: Bool
    var selectSource: (TranslationLanguage) -> Void
    var selectTarget: (TranslationLanguage) -> Void
    var swap: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(compact: false)
            row(compact: true)
        }
    }

    private func row(compact: Bool) -> some View {
        HStack(spacing: 7) {
            LanguageSwitch(side: .source, selection: direction.sourceLanguage, missing: missing,
                           compact: compact, showsKeys: showsKeys, select: selectSource)
                .modifier(LineGap(shape: Capsule()))
            SwapButton(direction: direction, showsKeys: showsKeys, action: swap)
                .modifier(LineGap(shape: Circle()))
            LanguageSwitch(side: .target, selection: direction.targetLanguage, missing: missing,
                           compact: compact, showsKeys: showsKeys, select: selectTarget)
                .modifier(LineGap(shape: Capsule()))
        }
        .fixedSize()
        .padding(.horizontal, 12)
    }
}

/// Interrupts the seam line shortly before a control instead of touching it.
private struct LineGap<S: Shape>: ViewModifier {
    var shape: S
    func body(content: Content) -> some View {
        content.padding(6).background(Color(nsColor: Palette.paper), in: shape)
    }
}

private struct LanguageSwitch: View {
    enum Side { case source, target }

    var side: Side
    var selection: TranslationLanguage
    var missing: Set<TranslationLanguage>
    var compact: Bool
    var showsKeys: Bool
    var select: (TranslationLanguage) -> Void
    @Namespace private var namespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(TranslationLanguage.allCases) { language in
                segment(language)
            }
        }
        .padding(3)
        .background(Color(nsColor: Palette.track), in: Capsule())
        .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.8), value: selection)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(side == .source ? "Translate from" : "Translate to")
    }

    private func segment(_ language: TranslationLanguage) -> some View {
        let isSelected = language == selection
        let name = compact ? language.rawValue.uppercased() : language.nativeName
        return Button { select(language) } label: {
            HStack(spacing: 3) {
                // The hidden bold copy reserves its width, so selecting a
                // language doesn't nudge its neighbours.
                Text(name).fontWeight(.semibold).hidden()
                    .overlay { Text(name).fontWeight(isSelected ? .semibold : .medium).fixedSize() }
                if missing.contains(language) {
                    Image(systemName: "arrow.down").font(.system(size: 9, weight: .bold))
                }
            }
            .font(.system(size: 13))
            .foregroundStyle(foreground(isSelected))
            .padding(.horizontal, 10)
            .frame(height: 28)
            .opacity(showsKeys ? 0 : 1)
            .background {
                if isSelected {
                    Capsule()
                        .fill(Color(nsColor: side == .target ? Palette.ink(language) : Palette.thumb))
                        .shadow(color: .black.opacity(0.14), radius: 1, y: 1)
                        .opacity(showsKeys ? 0 : 1)
                        .matchedGeometryEffect(id: "thumb", in: namespace)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .overlay { KeyChip((side == .source ? "⌥⌘" : "⌘") + String(language.key), isShown: showsKeys) }
        .help(missing.contains(language) ? "\(language.name) (pack not installed)" : language.name)
        .accessibilityLabel(language.name)
        .accessibilityValue(missing.contains(language) ? "Language pack not installed" : "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func foreground(_ isSelected: Bool) -> Color {
        guard isSelected else { return Color(nsColor: Palette.quiet) }
        return side == .target ? Color(nsColor: Palette.onInk) : .primary
    }
}

private struct SwapButton: View {
    var direction: TranslationDirection
    var showsKeys: Bool
    var action: () -> Void
    @State private var turns = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.left.arrow.right")
                .font(.system(size: 13, weight: .semibold))
                .rotationEffect(.degrees(turns * 180))
                .frame(width: 36, height: 36)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: Circle())
        .opacity(showsKeys ? 0 : 1)
        .overlay { KeyChip("⇧⌘S", isShown: showsKeys) }
        .help("Swap languages (⇧⌘S)")
        .accessibilityLabel("Swap \(direction.sourceName) and \(direction.targetName)")
        .onChange(of: direction) { old, new in
            guard new == old.reversed, !reduceMotion else { return }
            withAnimation(.spring(response: 0.42, dampingFraction: 0.75)) { turns += 1 }
        }
    }
}

/// The line between the panes. While a translation runs, a light travels along
/// it from the source to the target.
struct Seam: View {
    var axis: Axis
    var tint: Color
    var isActive: Bool
    @State private var start = Date.now
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Rectangle()
            .fill(.separator)
            .frame(width: axis == .vertical ? 1 : nil, height: axis == .horizontal ? 1 : nil)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay {
                if isActive {
                    if reduceMotion {
                        tint
                    } else {
                        TimelineView(.animation) { timeline in light(at: timeline.date) }
                    }
                }
            }
            .animation(.easeOut(duration: 0.25), value: isActive)
            .onChange(of: isActive) { _, active in if active { start = .now } }
            .accessibilityHidden(true)
    }

    private func light(at date: Date) -> some View {
        let head = date.timeIntervalSince(start).truncatingRemainder(dividingBy: 0.85) / 0.85 * 1.6 - 0.3
        let from: UnitPoint = axis == .horizontal ? .leading : .top
        let to: UnitPoint = axis == .horizontal ? .trailing : .bottom
        func stop(_ color: Color, _ location: Double) -> Gradient.Stop { .init(color: color, location: min(max(location, 0), 1)) }
        return LinearGradient(
            stops: [stop(tint.opacity(0), head - 0.3), stop(tint, head), stop(tint.opacity(0), head + 0.3)],
            startPoint: from, endPoint: to
        )
        .opacity(head > 1.25 ? 0 : 1)
    }
}

/// Shortcut label shown on top of a control while Command is held.
struct KeyChip: View {
    var keys: String
    var isShown: Bool

    init(_ keys: String, isShown: Bool) {
        self.keys = keys
        self.isShown = isShown
    }

    var body: some View {
        Text(keys)
            .font(.system(size: 12, weight: .semibold))
            .kerning(0.5)
            .foregroundStyle(Color(nsColor: Palette.paper))
            .padding(.horizontal, 7)
            .frame(height: 22)
            .background(.primary, in: RoundedRectangle(cornerRadius: 6))
            .fixedSize()
            .scaleEffect(isShown ? 1 : 0.9)
            .opacity(isShown ? 1 : 0)
            .animation(.easeOut(duration: 0.12), value: isShown)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
