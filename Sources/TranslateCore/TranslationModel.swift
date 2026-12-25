import Foundation
import Observation

@MainActor @Observable
public final class TranslationModel {
    public private(set) var sourceText = ""
    public private(set) var translatedText = ""
    public private(set) var direction: TranslationDirection = .dutchToEnglish
    public private(set) var availability: PackAvailability = .checking
    public private(set) var isTranslating = false
    public private(set) var errorMessage: String?
    /// The last result, kept only so the window needn't go blank while a new
    /// one is on its way. It doesn't match `sourceText` and can't be copied.
    public private(set) var staleTranslation = ""
    /// Why the current pair can't be translated. Unlike `availability`, it holds
    /// steady while a new check runs.
    public private(set) var packProblem: PackAvailability?
    /// Languages known to lack a pack; see `refreshMissingLanguages()`.
    public private(set) var missingLanguages: Set<TranslationLanguage> = []

    @ObservationIgnored private let service: any TranslationService
    @ObservationIgnored private var translationRevision: UInt64 = 0
    @ObservationIgnored private var availabilityRevision: UInt64 = 0
    @ObservationIgnored private var automaticTranslationTask: Task<Void, Never>?
    @ObservationIgnored private var skipsTypingPause = false

    public init(service: any TranslationService) { self.service = service }

    public var canTranslate: Bool {
        availability == .installed && !isTranslating && !sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var canCopy: Bool { !translatedText.isEmpty && !isTranslating && errorMessage == nil }

    public func updateSource(_ text: String) {
        guard text != sourceText else { return }
        invalidateTranslation()
        sourceText = text
        retireTranslation()
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { staleTranslation = "" }
        errorMessage = nil
        skipsTypingPause = false
        scheduleAutomaticTranslation()
    }

    public func clear() {
        invalidateTranslation()
        sourceText = ""
        translatedText = ""
        staleTranslation = ""
        errorMessage = nil
    }

    public func swap() {
        if canCopy {
            staleTranslation = sourceText
            sourceText = translatedText
            translatedText = ""
        } else {
            staleTranslation = ""
        }
        changeDirection(to: direction.reversed)
    }

    public func selectSource(_ language: TranslationLanguage) {
        guard language != direction.sourceLanguage else { return }
        if language == direction.targetLanguage { swap(); return }
        guard let selected = TranslationDirection.between(language, and: direction.targetLanguage) else { return }
        changeDirection(to: selected)
    }

    public func selectTarget(_ language: TranslationLanguage) {
        guard language != direction.targetLanguage else { return }
        if language == direction.sourceLanguage { swap(); return }
        guard let selected = TranslationDirection.between(direction.sourceLanguage, and: language) else { return }
        changeDirection(to: selected)
    }

    private func changeDirection(to selected: TranslationDirection) {
        invalidateTranslation()
        direction = selected
        retireTranslation()
        errorMessage = nil
        packProblem = nil
        skipsTypingPause = true
        availabilityRevision &+= 1
        availability = .checking
    }

    public func refreshAvailability() async {
        availabilityRevision &+= 1
        let revision = availabilityRevision
        let requestedDirection = direction
        availability = .checking
        let status = await service.availability(for: requestedDirection)
        guard revision == availabilityRevision, !Task.isCancelled else { return }
        settle(status)
        if status != .installed {
            invalidateTranslation()
            translatedText = ""
        } else if translatedText.isEmpty && errorMessage == nil {
            scheduleAutomaticTranslation()
        }
    }

    /// Works out which packs are absent. Apple reports status per pair only, but
    /// a working pair proves both of its languages, and a broken pair that
    /// contains a proven language points at the other one.
    public func refreshMissingLanguages() async {
        var broken: [TranslationDirection] = []
        var installed: Set<TranslationLanguage> = []
        for pair in [TranslationDirection.dutchToEnglish, .dutchToTurkish, .englishToTurkish] {
            switch await service.availability(for: pair) {
            case .installed: installed.formUnion([pair.sourceLanguage, pair.targetLanguage])
            case .needsDownload: broken.append(pair)
            case .checking, .unsupported: break
            }
        }
        guard !Task.isCancelled else { return }
        missingLanguages = installed.isEmpty
            ? []
            : Set(broken.flatMap { [$0.sourceLanguage, $0.targetLanguage] }).subtracting(installed)
    }

    public func translate() async {
        guard canTranslate else { return }
        automaticTranslationTask?.cancel()
        automaticTranslationTask = nil
        translationRevision &+= 1
        let revision = translationRevision
        availabilityRevision &+= 1
        let packRevision = availabilityRevision
        let text = sourceText
        let requestedDirection = direction
        isTranslating = true
        errorMessage = nil
        retireTranslation()
        defer { if revision == translationRevision { isTranslating = false } }

        let status = await service.availability(for: requestedDirection)
        guard revision == translationRevision, !Task.isCancelled else { return }
        if packRevision == availabilityRevision {
            guard status == .installed else {
                settle(status)
                return
            }
        } else {
            // A newer completed check is authoritative. The installed-only
            // session still refuses downloads if packs disappear after it.
            guard availability == .installed else { return }
        }

        do {
            let result = try await service.translate(text, direction: requestedDirection)
            guard revision == translationRevision, !Task.isCancelled else { return }
            translatedText = result
            staleTranslation = ""
        } catch is CancellationError {
            // Clearing, editing, and changing direction intentionally cancel work.
        } catch {
            guard revision == translationRevision, !Task.isCancelled else { return }
            if case TranslationServiceError.packsMissing = error {
                availabilityRevision &+= 1
                settle(.needsDownload)
            } else if case TranslationServiceError.unsupported = error {
                availabilityRevision &+= 1
                settle(.unsupported)
            } else {
                errorMessage = TranslationServiceError.failed.localizedDescription
                staleTranslation = ""
            }
        }
    }

    private func scheduleAutomaticTranslation() {
        automaticTranslationTask?.cancel()
        automaticTranslationTask = nil
        guard canTranslate else { return }
        // Wait for a pause in typing; a language change is already final.
        let pause: Duration = skipsTypingPause ? .zero : .milliseconds(500)
        skipsTypingPause = false
        automaticTranslationTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for: pause)
            } catch {
                return
            }
            guard !Task.isCancelled, let self else { return }
            self.automaticTranslationTask = nil
            await self.translate()
        }
    }

    private func settle(_ status: PackAvailability) {
        availability = status
        if status == .needsDownload || status == .unsupported {
            packProblem = status
            staleTranslation = ""
        } else {
            packProblem = nil
        }
    }

    private func retireTranslation() {
        guard !translatedText.isEmpty else { return }
        staleTranslation = translatedText
        translatedText = ""
    }

    private func invalidateTranslation() {
        automaticTranslationTask?.cancel()
        automaticTranslationTask = nil
        translationRevision &+= 1
        if isTranslating { service.cancel() }
        isTranslating = false
    }
}
