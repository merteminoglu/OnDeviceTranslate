# On-device Translate

A single native macOS window translates between Dutch, English, and Turkish in all six directions.

**One sheet, one strip.** Source above, translation below, no panels or fills. The strip on the seam holds every language control: source switch, swap, target switch. From 760 points wide the panes sit side by side and the strip moves into the title bar. Selecting the language used on the other side reverses the pair; identical languages are never allowed.

**One ink.** The only color on screen belongs to the language being translated into: Dutch orange, English blue, Turkish turquoise. It colors the translation, caret, target switch, progress light, and Copy. Increase Contrast replaces the palette with system colors.

**Text sets the size.** Both panes share one type size, from 56 to 17 points, chosen as the largest that is comfortable for the length and fits without scrolling. Text may shrink while typing but grows only when a result arrives.

**Never blank.** The last translation stays, dimmed, until a new one replaces it. It is kept apart from the current result and cannot be copied. Missing packs and failures use the translation pane only; the source text stays visible and editable.

**Quiet by default.** There is no Translate button, since typing already translates; Command Return remains. Holding Command shows shortcuts on the controls. Glass is used for controls only, and solid ink for primary buttons, because tinted glass loses its contrast in an inactive window.

Pointing at a sentence highlights its counterpart. The engine gives no alignment, so sentences are matched by position within a paragraph, a paragraph with unequal counts is matched as a whole, and texts with unequal paragraphs are not matched. Use system typography, accessible controls, and automatic light/dark appearance. Start with empty text. Keep text in memory only. Writing Tools stay off, because they can send text to a server.

Use SwiftUI, AppKit for native window/editor integration, and Apple's Translation framework. Require macOS 26.0 so `TranslationSession(installedSource:target:)` guarantees the session cannot request language downloads. Check pair availability before translation. Missing packs produce a message with instructions for System Settings > General > Language & Region > Translation Languages, and a Check Again button. Apple reports status per pair; compare pairs to name the missing language, and name none when no pair works. Never download packs from the app. The packaged app uses App Sandbox with no network client/server entitlements, no third-party dependencies, and no telemetry.

Keep service integration separate from observable UI state. Cancel obsolete requests; also use request identities to reject late results when source text, direction, or availability changes. Empty input cannot translate. Clear cancels work and empties both fields. Choosing a different source or target preserves input, cancels pending work, retires the output, and checks the new pair’s installed packs. The strip remains available when a pack is missing so another installed pair can be selected. Swap uses an existing valid translation as the new source, or preserves untranslated input. Translation failures preserve input and offer retry. Copy always copies only a current successful result.

Deliver a Swift package that opens in Xcode, a reproducible app-bundle build script, a signed development `.app`, tests, and concise usage instructions. Verify compilation, behavioral tests, signature/entitlements, and native runtime as the environment permits. Report any installed-pack or UI-permission limits explicitly.
