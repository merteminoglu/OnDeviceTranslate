import CoreGraphics
import Testing
@testable import TranslateCore

@Suite struct TypeScaleTests {
    @Test func aWordIsLargerThanASentenceAndASentenceThanALetter() {
        let word = TypeScale.size(characters: 12) { _ in true }
        let sentence = TypeScale.size(characters: 65) { _ in true }
        let letter = TypeScale.size(characters: 400) { _ in true }
        #expect(word == 56)
        #expect(sentence == 32)
        #expect(letter == 22)
    }

    @Test func shrinksToTheLargestSizeThatFits() {
        #expect(TypeScale.size(characters: 65) { $0 <= 25 } == 24)
    }

    @Test func textThatNeverFitsStopsAtTheSmallestSize() {
        #expect(TypeScale.size(characters: 65) { _ in false } == 17)
    }

    // While a translation is pending, text may shrink but must not jump up.
    @Test func limitPreventsGrowing() {
        #expect(TypeScale.size(characters: 12, limit: 29) { _ in true } == 29)
        #expect(TypeScale.size(characters: 12, limit: 5) { _ in true } == 17)
    }

    @Test func emptyWindowUsesThePlaceholderSize() {
        #expect(TypeScale.size(characters: 0) { _ in true } == TypeScale.empty)
    }

    // Laying out a pasted book at every step would stall typing.
    @Test func veryLongTextIsNotMeasured() {
        var measured = 0
        let size = TypeScale.size(characters: 5_000) { _ in measured += 1; return true }
        #expect(size == 17)
        #expect(measured == 0)
    }
}
