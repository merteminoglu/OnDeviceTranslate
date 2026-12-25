import AppKit
import SwiftUI
import TranslateCore

struct TranslatorView: View {
    let model: TranslationModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var fitter = TypeFitter()
    @State private var command = CommandKeyMonitor()
    @State private var pairs: SentencePairs?
    @State private var hovered: Int?
    @State private var swaps = 0
    @State private var copies = 0
    @State private var copied = false

    var body: some View {
        GeometryReader { window in
            content(Panes(window.size))
        }
        .ignoresSafeArea()
        .background(Color(nsColor: Palette.paper).ignoresSafeArea())
        .background(WindowConfiguration())
        .task(id: model.direction) { await refresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await refresh() } } else { command.release() }
        }
        .onChange(of: model.direction) { old, new in
            if new == old.reversed { swaps += 1 }
        }
        .onChange(of: model.translatedText) { _, text in
            copied = false
            hovered = nil
            pairs = text.isEmpty ? nil : SentencePairs(
                source: model.sourceText, in: model.direction.sourceLanguage,
                target: text, in: model.direction.targetLanguage
            )
        }
        .task(id: copies) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(1.6))
            if !Task.isCancelled { withAnimation(.snappy) { copied = false } }
        }
        .onAppear { command.start() }
        .onDisappear { command.stop() }
    }

    private var ink: NSColor { Palette.ink(model.direction.targetLanguage) }
    private var isStale: Bool { model.translatedText.isEmpty }
    private var shownTranslation: String { isStale ? model.staleTranslation : model.translatedText }

    private var problem: ResultMessage.Reason? {
        switch model.packProblem {
        case .needsDownload:
            let pair = [model.direction.sourceLanguage, model.direction.targetLanguage]
            return .missingPacks(pair.filter(model.missingLanguages.contains))
        case .unsupported: return .unsupported
        default: return model.errorMessage == nil ? nil : .failed
        }
    }

    private func content(_ panes: Panes) -> some View {
        let size = fitter.size(
            source: model.sourceText, target: shownTranslation, panes: panes,
            canGrow: !model.translatedText.isEmpty
        )
        return ZStack(alignment: .topLeading) {
            source(panes, size)
                .modifier(Crossing(trigger: swaps, distance: panes.crossing, isOff: reduceMotion))
                .place(panes.source)
            result(panes, size)
                .modifier(Crossing(trigger: swaps, distance: CGSize(width: -panes.crossing.width, height: -panes.crossing.height), isOff: reduceMotion))
                .place(panes.result)
            Seam(axis: panes.isWide ? .vertical : .horizontal, tint: Color(nsColor: ink), isActive: model.isTranslating)
                .place(panes.line)
            LanguageStrip(
                direction: model.direction, missing: model.missingLanguages, showsKeys: command.isHeld,
                selectSource: model.selectSource, selectTarget: model.selectTarget, swap: model.swap
            )
            .place(panes.strip)
            if !model.sourceText.isEmpty {
                clearButton
                    .place(panes.clear)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: model.sourceText.isEmpty)
    }

    // MARK: - Panes

    private func source(_ panes: Panes, _ size: CGFloat) -> some View {
        let language = model.direction.sourceLanguage
        return TextPane(
            text: model.sourceText, size: size, color: .labelColor, tint: ink,
            insets: panes.sourceInsets, highlight: highlight(\.source),
            label: "\(language.name) text to translate",
            onEdit: model.updateSource, onTranslate: translate,
            onHover: { location in hovered = location.flatMap { pairs?.index(ofSource: $0) } }
        )
        .overlay(alignment: .top) {
            // Long text scrolls away under the window buttons.
            if !panes.isWide { EdgeFade(edge: .top, length: Panes.titleBar, solid: 0.75) }
        }
        .overlay(alignment: .bottom) { EdgeFade(edge: .bottom, length: panes.isWide ? 24 : 12) }
        .overlay(alignment: .topLeading) {
            if model.sourceText.isEmpty {
                placeholder(language, color: Palette.quiet).padding(.top, panes.sourceInsets.top)
            }
        }
    }

    private func result(_ panes: Panes, _ size: CGFloat) -> some View {
        let language = model.direction.targetLanguage
        return ZStack(alignment: .topLeading) {
            if let problem {
                ResultMessage(reason: problem, direction: model.direction, hasText: !model.sourceText.isEmpty, retry: retry)
                    .padding(.horizontal, TextStyle.margin)
                    .padding(.top, panes.resultInsets.top)
                    .transition(.opacity)
            } else {
                TextPane(
                    text: shownTranslation, size: size, color: ink, tint: ink,
                    insets: panes.resultInsets, highlight: highlight(\.target),
                    label: "\(language.name) translation",
                    onHover: { location in hovered = location.flatMap { pairs?.index(ofTarget: $0) } }
                )
                .overlay(alignment: .bottom) { EdgeFade(edge: .bottom, length: 24) }
                .opacity(isStale ? 0.34 : 1)
                .animation(.easeOut(duration: 0.2), value: isStale)
                if model.sourceText.isEmpty {
                    placeholder(language, color: ink.withAlphaComponent(0.75)).padding(.top, panes.resultInsets.top)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(alignment: .bottomTrailing) {
            if !shownTranslation.isEmpty { copyButton.padding(18).transition(.opacity) }
        }
        .overlay(alignment: .bottomLeading) {
            if model.sourceText.isEmpty, problem == nil {
                Label("Works offline. Nothing leaves this Mac.", systemImage: "lock.fill")
                    .labelIconToTitleSpacing(5)
                    .font(.system(size: 12))
                    .foregroundStyle(Color(nsColor: Palette.quiet))
                    .padding(.leading, TextStyle.margin)
                    .padding(.bottom, 24)
                    .help("Translations use Apple’s installed models on this Mac. The app has no network access.")
            }
        }
        .animation(.easeOut(duration: 0.18), value: problem)
    }

    private func placeholder(_ language: TranslationLanguage, color: NSColor) -> some View {
        Text(language.placeholder)
            .font(.system(size: TypeScale.empty))
            .foregroundStyle(Color(nsColor: color))
            .padding(.horizontal, TextStyle.margin)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func highlight(_ side: KeyPath<SentencePairs, [NSRange]>) -> NSRange? {
        guard let hovered, let ranges = pairs?[keyPath: side], ranges.indices.contains(hovered) else { return nil }
        return ranges[hovered]
    }

    // MARK: - Buttons

    private var clearButton: some View {
        Button(action: model.clear) {
            Image(systemName: "xmark")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color(nsColor: Palette.quiet))
                .opacity(command.isHeld ? 0 : 1)
                .frame(width: 28, height: 28)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .overlay { KeyChip("⌘K", isShown: command.isHeld) }
        .help("Clear text (⌘K)")
        .accessibilityLabel("Clear text")
    }

    private var copyButton: some View {
        Button(action: copy) {
            Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                .labelIconToTitleSpacing(6)
                .contentTransition(.symbolEffect(.replace))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color(nsColor: copied ? Palette.onInk : ink))
                .opacity(command.isHeld ? 0 : 1)
                .padding(.horizontal, 14)
                .frame(height: 34)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .modifier(ControlSurface(fill: copied ? ink : nil))
        .overlay { KeyChip("⇧⌘C", isShown: command.isHeld) }
        .disabled(!model.canCopy)
        .opacity(model.canCopy ? 1 : 0.4)
        .help("Copy translation (⇧⌘C)")
        .accessibilityLabel(copied ? "Copied" : "Copy translation")
    }

    // MARK: - Actions

    private func refresh() async {
        await model.refreshAvailability()
        await model.refreshMissingLanguages()
    }

    private func translate() { Task { await model.translate() } }

    private func retry() {
        Task { if model.packProblem == nil { await model.translate() } else { await refresh() } }
    }

    private func copy() {
        guard copyTranslation(model) else { return }
        withAnimation(.snappy) { copied = true }
        copies += 1
    }
}

/// Frames of everything in the window. Tall windows stack the panes with the
/// strip between them; wide ones put them side by side under it.
private struct Panes: Equatable {
    static let titleBar: CGFloat = 52
    static let seam: CGFloat = 56

    let isWide: Bool
    let source, result, strip, line, clear: CGRect
    let sourceInsets, resultInsets: NSEdgeInsets
    /// How far the two texts travel when they swap places.
    let crossing: CGSize

    init(_ size: CGSize) {
        isWide = size.width >= 760
        let bar = Self.titleBar
        if isWide {
            let half = (size.width / 2).rounded()
            let height = max(0, size.height - bar)
            strip = CGRect(x: 0, y: 0, width: size.width, height: bar)
            source = CGRect(x: 0, y: bar, width: half, height: height)
            result = CGRect(x: half, y: bar, width: size.width - half, height: height)
            line = CGRect(x: half - 1, y: bar, width: 2, height: height)
            clear = CGRect(x: half - 44, y: size.height - 49, width: 28, height: 28)
            sourceInsets = NSEdgeInsets(top: 16, left: 0, bottom: 56, right: 0)
            resultInsets = NSEdgeInsets(top: 16, left: 0, bottom: 64, right: 0)
            crossing = CGSize(width: half, height: 0)
        } else {
            let height = max(0, ((size.height - bar - Self.seam) / 2).rounded())
            source = CGRect(x: 0, y: 0, width: size.width, height: bar + height)
            strip = CGRect(x: 0, y: source.maxY, width: size.width, height: Self.seam)
            result = CGRect(x: 0, y: strip.maxY, width: size.width, height: max(0, size.height - strip.maxY))
            line = CGRect(x: 0, y: strip.midY.rounded() - 1, width: size.width, height: 2)
            clear = CGRect(x: size.width - 42, y: 12, width: 28, height: 28)
            sourceInsets = NSEdgeInsets(top: bar + 4, left: 0, bottom: 12, right: 0)
            resultInsets = NSEdgeInsets(top: 8, left: 0, bottom: 64, right: 0)
            crossing = CGSize(width: 0, height: height + Self.seam)
        }
    }

    func textArea(_ frame: CGRect, _ insets: NSEdgeInsets) -> CGSize {
        CGSize(width: frame.width, height: frame.height - insets.top - insets.bottom)
    }

    static func == (a: Panes, b: Panes) -> Bool { a.source == b.source && a.result == b.result && a.isWide == b.isWide }
}

/// Caches the type size, which has to be known while the window lays itself out.
@MainActor
private final class TypeFitter {
    private struct Key: Equatable {
        var source, target: String
        var panes: Panes
        var canGrow: Bool
    }
    private var key: Key?
    private var size = TypeScale.empty

    func size(source: String, target: String, panes: Panes, canGrow: Bool) -> CGFloat {
        let key = Key(source: source, target: target, panes: panes, canGrow: canGrow)
        guard key != self.key else { return size }
        self.key = key
        size = source.isEmpty ? TypeScale.empty : TypeScale.size(
            characters: max(source.count, target.count),
            limit: canGrow ? .infinity : size
        ) {
            TextStyle.fits(source, size: $0, in: panes.textArea(panes.source, panes.sourceInsets))
                && TextStyle.fits(target, size: $0, in: panes.textArea(panes.result, panes.resultInsets))
        }
        return size
    }
}

/// Moves a pane in from the other one's place when the languages swap.
private struct Crossing: ViewModifier {
    var trigger: Int
    var distance: CGSize
    var isOff: Bool

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: 0.0, trigger: trigger) { view, progress in
            view
                .offset(isOff ? .zero : CGSize(width: distance.width * progress, height: distance.height * progress))
                .opacity(1 - progress * 0.85)
        } keyframes: { _ in
            MoveKeyframe(1)
            // Not a spring: one cut off at its duration leaves the pane a few
            // points out of place for good.
            LinearKeyframe(0, duration: 0.44, timingCurve: .easeOut)
        }
    }
}

/// Dissolves scrolled text into the paper instead of cutting it off.
private struct EdgeFade: View {
    var edge: VerticalEdge
    var length: CGFloat
    /// Part of the length, from the edge inwards, that hides text completely.
    var solid = 0.0

    var body: some View {
        let paper = Color(nsColor: Palette.paper)
        LinearGradient(
            stops: [.init(color: paper, location: solid), .init(color: paper.opacity(0), location: 1)],
            startPoint: edge == .top ? .top : .bottom,
            endPoint: edge == .top ? .bottom : .top
        )
        .frame(height: length)
        .allowsHitTesting(false)
    }
}

private extension View {
    func place(_ frame: CGRect) -> some View {
        self.frame(width: frame.width, height: frame.height).offset(x: frame.minX, y: frame.minY)
    }
}

private struct WindowConfiguration: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { ConfiguringView() }
    func updateNSView(_ view: NSView, context: Context) {}

    @MainActor private final class ConfiguringView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            window.isRestorable = false
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.titlebarSeparatorStyle = .none
            window.styleMask.insert(.fullSizeContentView)
            // An empty toolbar gives the taller title bar that centers the
            // window buttons on the language strip.
            window.toolbar = NSToolbar()
            window.toolbarStyle = .unified
        }
    }
}
