import Foundation
import NaturalLanguage

/// Matches each source sentence to its translation by position. The engine
/// gives no alignment and sometimes merges sentences, so a paragraph whose
/// sentence counts differ is matched as a whole, and texts whose paragraph
/// counts differ not at all: no highlight is better than a wrong one.
public struct SentencePairs: Equatable, Sendable {
    public let source: [NSRange]
    public let target: [NSRange]

    public init?(source: String, in sourceLanguage: TranslationLanguage, target: String, in targetLanguage: TranslationLanguage) {
        let sources = Self.paragraphs(source, sourceLanguage)
        let targets = Self.paragraphs(target, targetLanguage)
        guard sources.count == targets.count else { return nil }
        var pairs: (source: [NSRange], target: [NSRange]) = ([], [])
        for (from, to) in zip(sources, targets) {
            let matches = from.count == to.count
            pairs.source += matches ? from : [Self.span(from)]
            pairs.target += matches ? to : [Self.span(to)]
        }
        guard pairs.source.count > 1 else { return nil }
        self.source = pairs.source
        self.target = pairs.target
    }

    public func index(ofSource location: Int) -> Int? {
        source.firstIndex { NSLocationInRange(location, $0) }
    }

    public func index(ofTarget location: Int) -> Int? {
        target.firstIndex { NSLocationInRange(location, $0) }
    }

    private static func span(_ sentences: [NSRange]) -> NSRange {
        sentences.dropFirst().reduce(sentences[0], NSUnionRange)
    }

    /// Sentences of each paragraph that has any.
    private static func paragraphs(_ text: String, _ language: TranslationLanguage) -> [[NSRange]] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        tokenizer.setLanguage(NLLanguage(rawValue: language.rawValue))
        return text.split(whereSeparator: \.isNewline)
            .map { sentences(in: $0.startIndex..<$0.endIndex, of: text, tokenizer) }
            .filter { !$0.isEmpty }
    }

    private static func sentences(in paragraph: Range<String.Index>, of text: String, _ tokenizer: NLTokenizer) -> [NSRange] {
        tokenizer.tokens(for: paragraph).compactMap { token in
            let range = token.clamped(to: paragraph)
            // Tokens include the space or line break that follows the sentence.
            var end = range.upperBound
            while end > range.lowerBound, text[text.index(before: end)].isWhitespace {
                end = text.index(before: end)
            }
            return end > range.lowerBound ? NSRange(range.lowerBound..<end, in: text) : nil
        }
    }
}
