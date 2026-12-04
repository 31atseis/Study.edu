import CoreGraphics
import Ingest
import Testing

struct MarkupTests {
    @Test
    func recognizesRussianBlocksAndKeepsWrappedText() {
        let blocks = Markup.blocks(from: [
            RecognizedLine(text: "Тема 2. Производные"),
            RecognizedLine(text: "Определение 2.1: Производная функции"),
            RecognizedLine(text: "в точке — предел разностного отношения."),
            RecognizedLine(text: "Теорема. Производная суммы"),
            RecognizedLine(text: "Доказательство. По определению."),
            RecognizedLine(text: "Задача № 3. Найдите производную."),
            RecognizedLine(text: "Пример: возьмём квадрат."),
            RecognizedLine(text: "Экзаменационный билет № 7")
        ])

        #expect(blocks.map(\.kind) == [.heading, .definition, .theorem, .proof, .problem, .example, .ticket])
        #expect(blocks[1].text == "Определение 2.1: Производная функции\nв точке — предел разностного отношения.")
    }

    @Test
    func recognizesEnglishBlocksAndNumberedProblems() {
        let blocks = Markup.blocks(from: [
            RecognizedLine(text: "  # Linear algebra  "),
            RecognizedLine(text: "Definition: A vector space"),
            RecognizedLine(text: "lemma 4. A basis exists."),
            RecognizedLine(text: "Proof: Extend the set."),
            RecognizedLine(text: "Exercise 2. Find a basis."),
            RecognizedLine(text: "1.2. Prove uniqueness."),
            RecognizedLine(text: "(3) Compute the dimension."),
            RecognizedLine(text: "Example—The trivial vector space."),
            RecognizedLine(text: "Exam ticket #10")
        ])

        #expect(blocks.map(\.kind) == [.heading, .definition, .theorem, .proof, .problem, .problem, .problem, .example, .ticket])
        #expect(blocks[0].text == "# Linear algebra")
    }

    @Test
    func separatesParagraphsAndIgnoresKeywordPrefixes() {
        let blocks = Markup.blocks(from: [
            RecognizedLine(text: "О доказательстве теоремы"),
            RecognizedLine(text: "Definitions are useful."),
            RecognizedLine(text: " "),
            RecognizedLine(text: "Следующий абзац."),
            RecognizedLine(text: "  ")
        ])

        #expect(blocks.map(\.kind) == [.text, .text])
        #expect(blocks.map(\.text) == ["О доказательстве теоремы\nDefinitions are useful.", "Следующий абзац."])
        #expect(Markup.blocks(from: []).isEmpty)
    }

    @Test
    func combinesRegionsAndMarksLowestOCRConfidence() {
        let first = CGRect(x: 0.1, y: 0.2, width: 0.4, height: 0.03)
        let second = CGRect(x: 0.12, y: 0.24, width: 0.7, height: 0.03)
        let distant = CGRect(x: 0.1, y: 0.5, width: 0.4, height: 0.03)
        let blocks = Markup.blocks(from: [
            RecognizedLine(text: "Definition. A prime number", confidence: 0.94, region: first),
            RecognizedLine(text: "has exactly two positive divisors.", confidence: 0.42, region: second),
            RecognizedLine(text: "Two is the first prime.", region: distant)
        ])

        #expect(blocks.map(\.kind) == [.definition, .text])
        #expect(blocks[0].region == first.union(second))
        #expect(blocks[0].confidence == 0.42)
        #expect(blocks[0].needsReview)
        #expect(blocks[1].region == distant)
        #expect(blocks[1].confidence == nil)
        #expect(!blocks[1].needsReview)
    }
}
