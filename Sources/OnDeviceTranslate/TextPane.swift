import AppKit
import SwiftUI
import TranslateCore

/// Shared text metrics, so measuring and drawing can't disagree.
enum TextStyle {
    static let margin: CGFloat = 32

    static func attributes(size: CGFloat, color: NSColor = .labelColor) -> [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = lineSpacing(size)
        return [.font: NSFont.systemFont(ofSize: size), .foregroundColor: color, .paragraphStyle: paragraph]
    }

    static func lineSpacing(_ size: CGFloat) -> CGFloat { (size * 0.1).rounded() }

    static func fits(_ text: String, size: CGFloat, in area: CGSize) -> Bool {
        guard !text.isEmpty else { return true }
        let attributes = attributes(size: size)
        let width = area.width - margin * 2
        // A word wider than the pane would be split mid-word.
        let longest = text.split(whereSeparator: \.isWhitespace).max { $0.count < $1.count } ?? ""
        guard (String(longest) as NSString).size(withAttributes: attributes).width <= width else { return false }
        let bounds = (text as NSString).boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attributes
        )
        return bounds.height <= area.height
    }
}

/// One of the two panes: the editable source, or the selectable translation.
struct TextPane: NSViewRepresentable {
    var text: String
    var size: CGFloat
    var color: NSColor
    var tint: NSColor
    var insets: NSEdgeInsets
    var highlight: NSRange?
    var label: String
    var onEdit: ((String) -> Void)?
    var onTranslate: () -> Void = {}
    var onHover: (Int?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let editor = PaneTextView.make()
        editor.delegate = context.coordinator
        editor.drawsBackground = false
        editor.isRichText = false
        editor.isEditable = onEdit != nil
        editor.isSelectable = true
        editor.allowsUndo = onEdit != nil
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticSpellingCorrectionEnabled = false
        editor.isContinuousSpellCheckingEnabled = false
        // Writing Tools may hand text to a server, which would break the app's
        // promise that nothing leaves the Mac.
        editor.writingToolsBehavior = .none
        editor.textContainerInset = NSSize(width: TextStyle.margin, height: 0)
        editor.textContainer?.lineFragmentPadding = 0
        editor.textContainer?.widthTracksTextView = true
        editor.isHorizontallyResizable = false
        editor.isVerticallyResizable = true
        editor.autoresizingMask = [.width]
        editor.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)

        let scroll = PaneScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        scroll.automaticallyAdjustsContentInsets = false
        scroll.documentView = editor
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let editor = scroll.documentView as? PaneTextView else { return }
        context.coordinator.parent = self
        editor.onTranslate = onTranslate
        editor.onHover = onHover
        editor.label = label
        if !NSEdgeInsetsEqual(scroll.contentInsets, insets) { scroll.contentInsets = insets }

        let isNewText = editor.string != text
        if isNewText {
            editor.string = text
            // An external Clear or Swap starts a new document; undo must not
            // resurrect the preceding translation's source text.
            editor.undoManager?.removeAllActions()
            editor.setSelectedRange(NSRange(location: text.utf16.count, length: 0))
        }
        editor.insertionPointColor = tint
        editor.selectedTextAttributes = [.backgroundColor: tint.withAlphaComponent(0.24)]
        editor.apply(size: size, color: color, force: isNewText)
        editor.highlight = highlight.map { ($0, tint.withAlphaComponent(0.16)) }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: TextPane
        init(_ parent: TextPane) { self.parent = parent }

        func textDidChange(_ notification: Notification) {
            guard let editor = notification.object as? NSTextView else { return }
            parent.onEdit?(editor.string)
        }
    }
}

/// Keeps the text view at least as tall as the pane, so a click anywhere in the
/// blank space places the caret.
private final class PaneScrollView: NSScrollView {
    override func tile() {
        super.tile()
        guard let editor = documentView as? NSTextView else { return }
        let height = max(0, contentSize.height - contentInsets.top - contentInsets.bottom)
        guard editor.minSize.height != height else { return }
        editor.minSize = NSSize(width: 0, height: height)
        editor.sizeToFit()
    }
}

@MainActor
private final class PaneTextView: NSTextView {
    var onTranslate: (() -> Void)?
    var onHover: ((Int?) -> Void)?
    var highlight: (range: NSRange, color: NSColor)? {
        didSet {
            guard oldValue?.range != highlight?.range || oldValue?.color != highlight?.color else { return }
            needsDisplay = true
        }
    }
    /// Answered on request rather than set: assigning an accessibility label
    /// while a press is being handled makes that press report failure.
    var label = ""
    private var ownedStorage: NSTextStorage?
    private var applied: (size: CGFloat, color: NSColor)?

    /// Uses the layout-manager text system, whose line rectangles the highlight
    /// needs. A hand-built stack has to keep its own storage alive.
    static func make() -> PaneTextView {
        let storage = NSTextStorage()
        let manager = NSLayoutManager()
        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        storage.addLayoutManager(manager)
        manager.addTextContainer(container)
        let view = PaneTextView(frame: .zero, textContainer: container)
        view.ownedStorage = storage
        return view
    }

    func apply(size: CGFloat, color: NSColor, force: Bool) {
        guard force || applied?.size != size || applied?.color != color else { return }
        // Restyling would break an accent or input-method composition.
        guard !hasMarkedText() else { return }
        applied = (size, color)
        let attributes = TextStyle.attributes(size: size, color: color)
        defaultParagraphStyle = attributes[.paragraphStyle] as? NSParagraphStyle
        typingAttributes = attributes
        if let textStorage { textStorage.setAttributes(attributes, range: NSRange(location: 0, length: textStorage.length)) }
    }

    override func accessibilityLabel() -> String? { label }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if isEditable { window?.makeFirstResponder(self) }
    }

    override func keyDown(with event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        if modifiers == .command, event.keyCode == 36 || event.keyCode == 76 {
            onTranslate?()
            return
        }
        super.keyDown(with: event)
    }

    // MARK: Sentence highlight

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        guard let highlight, let layoutManager, let textContainer,
              NSMaxRange(highlight.range) <= (string as NSString).length else { return }
        let glyphs = layoutManager.glyphRange(forCharacterRange: highlight.range, actualCharacterRange: nil)
        let origin = textContainerOrigin
        highlight.color.setFill()
        layoutManager.enumerateLineFragments(forGlyphRange: glyphs) { _, used, _, line, _ in
            guard let part = line.intersection(glyphs) else { return }
            var box = layoutManager.boundingRect(forGlyphRange: part, in: textContainer)
            box.size.height = min(box.height, used.height)
            box = box.offsetBy(dx: origin.x, dy: origin.y).insetBy(dx: -4, dy: 0)
            NSBezierPath(roundedRect: box, xRadius: 5, yRadius: 5).fill()
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.filter { $0.owner === self && $0.userInfo?["pane"] != nil }.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: ["pane": true]
        ))
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        onHover?(characterIndex(under: convert(event.locationInWindow, from: nil)))
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        onHover?(nil)
    }

    private func characterIndex(under point: NSPoint) -> Int? {
        guard let layoutManager, let textContainer, layoutManager.numberOfGlyphs > 0 else { return nil }
        let location = NSPoint(x: point.x - textContainerOrigin.x, y: point.y - textContainerOrigin.y)
        let glyph = layoutManager.glyphIndex(for: location, in: textContainer)
        guard layoutManager.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: textContainer).contains(location) else { return nil }
        return layoutManager.characterIndexForGlyph(at: glyph)
    }
}
