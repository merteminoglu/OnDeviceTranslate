import AppKit
import Observation

/// Reports when Command is held on its own, long enough not to be the start of
/// an ordinary shortcut. Watches only events sent to this app, which needs no
/// Accessibility or Input Monitoring permission.
@MainActor @Observable
final class CommandKeyMonitor {
    private(set) var isHeld = false
    @ObservationIgnored private var monitor: Any?
    @ObservationIgnored private var pending: Task<Void, Never>?

    func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .keyDown]) { [weak self] event in
            let isCommandAlone = event.type == .flagsChanged
                && event.modifierFlags.intersection([.command, .option, .shift, .control]) == .command
            MainActor.assumeIsolated { self?.update(isCommandAlone) }
            return event
        }
    }

    func stop() {
        monitor.map(NSEvent.removeMonitor)
        monitor = nil
        release()
    }

    /// Also called when the app loses focus: ⌘Tab never delivers the key-up.
    func release() { update(false) }

    private func update(_ isCommandAlone: Bool) {
        pending?.cancel()
        pending = nil
        guard isCommandAlone else {
            if isHeld { isHeld = false }
            return
        }
        pending = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { self?.isHeld = true }
        }
    }
}
