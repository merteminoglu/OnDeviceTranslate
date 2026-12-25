import Foundation
import Testing
@testable import TranslateCore

@Suite struct SentencePairsTests {
    private func strings(_ ranges: [NSRange], in text: String) -> [String] {
        ranges.map { (text as NSString).substring(with: $0) }
    }

    @Test func pairsSentencesInOrderWithoutTrailingSpace() throws {
        let dutch = "Zullen we morgen samen koffie drinken? Ik ben vanaf tien uur vrij."
        let turkish = "Yarın birlikte kahve içelim mi? Saat ondan itibaren müsaitim."
        let pairs = try #require(SentencePairs(source: dutch, in: .dutch, target: turkish, in: .turkish))
        #expect(strings(pairs.source, in: dutch) == ["Zullen we morgen samen koffie drinken?", "Ik ben vanaf tien uur vrij."])
        #expect(strings(pairs.target, in: turkish) == ["Yarın birlikte kahve içelim mi?", "Saat ondan itibaren müsaitim."])
    }

    @Test func differentSentenceCountsAreNotPaired() {
        #expect(SentencePairs(source: "Kom je? Ik wacht.", in: .dutch, target: "Are you coming, because I am waiting.", in: .english) == nil)
    }

    @Test func aSingleSentenceNeedsNoPairing() {
        #expect(SentencePairs(source: "Hallo.", in: .dutch, target: "Hello.", in: .english) == nil)
    }

    @Test func locationsMapToTheirSentence() throws {
        let source = "Kom je? 👋 Ik wacht."
        let target = "Are you coming? 👋 I am waiting."
        let pairs = try #require(SentencePairs(source: source, in: .dutch, target: target, in: .english))
        #expect(pairs.index(ofSource: 0) == 0)
        #expect(pairs.index(ofSource: (source as NSString).length - 1) == pairs.source.count - 1)
        #expect(pairs.index(ofTarget: 1) == 0)
        #expect(pairs.index(ofSource: 10_000) == nil)
    }

    @Test func paragraphBreaksAreOutsideSentences() throws {
        let source = "Bedankt.\n\nTot morgen."
        let pairs = try #require(SentencePairs(source: source, in: .dutch, target: "Thanks.\n\nSee you tomorrow.", in: .english))
        #expect(strings(pairs.source, in: source) == ["Bedankt.", "Tot morgen."])
        #expect(pairs.index(ofSource: 9) == nil)
    }

    // Real engine output: the last two Dutch sentences became one in Turkish.
    @Test func mergedSentencesOnlyCoarsenTheirOwnParagraph() throws {
        let dutch = "Bedankt voor uw bericht. We nemen contact op.\n\nHeeft u vragen? Dan kunt u ons bellen."
        let turkish = "Mesajınız için teşekkür ederiz. Sizinle iletişime geçeceğiz.\n\nSorularınız varsa bizi arayabilirsiniz."
        let pairs = try #require(SentencePairs(source: dutch, in: .dutch, target: turkish, in: .turkish))
        #expect(strings(pairs.source, in: dutch) == ["Bedankt voor uw bericht.", "We nemen contact op.", "Heeft u vragen? Dan kunt u ons bellen."])
        #expect(strings(pairs.target, in: turkish) == ["Mesajınız için teşekkür ederiz.", "Sizinle iletişime geçeceğiz.", "Sorularınız varsa bizi arayabilirsiniz."])
    }

    @Test func differentParagraphCountsAreNotPaired() {
        #expect(SentencePairs(source: "Een.\nTwee.", in: .dutch, target: "One. Two.", in: .english) == nil)
    }
}
