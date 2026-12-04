import MathKit
import Testing

struct ParserTests {
    @Test
    func parsesExactArithmeticAndPrecedence() {
        #expect(MathParser.rational(#"\frac{3}{2} - sqrt(1/4)"#) == Rational(1))
        #expect(MathParser.rational("0.125") == Rational(1, 8))
        #expect(MathParser.integer("-2^2") == -4)
        #expect(MathParser.integer("2^3^2") == 512)
        #expect(MathParser.rational("2^-3") == Rational(1, 8))
        #expect(MathParser.rational("1/0") == nil)
        #expect(MathParser.rational("(3}") == nil)
        #expect(Rational(Int.min, Int.min) == Rational(1))
        #expect(Rational(Int.min, 2)?.dividing(by: Rational(Int.min, 3)!) == Rational(3, 2))
    }

    @Test
    func parsesStructuredAnswers() {
        #expect(MathParser.vector("[-4; sqrt(16); 2^3]") == [-4, 4, 8])
        #expect(MathParser.vector(#"\begin{pmatrix}1\\2\end{pmatrix}"#) == [1, 2])
        #expect(MathParser.matrix("[[1,2],[3,4]]") == [[1, 2], [3, 4]])
        #expect(MathParser.matrix(#"\begin{bmatrix}1&2\\3&4\end{bmatrix}"#) == [[1, 2], [3, 4]])
        #expect(MathParser.matrix("[[1],[2,3]]") == nil)
    }

    @Test
    func testsEquivalenceWithoutIgnoringDomain() {
        #expect(MathParser.equivalent("(x+2)(x-2)", to: "x^2-4"))
        #expect(MathParser.equivalent("sqrt(x^2)", to: "abs(x)"))
        #expect(!MathParser.equivalent("sqrt(x^2)", to: "x"))
        #expect(!MathParser.equivalent("(x-1/3)/(x-1/3)", to: "1"))
        #expect(!MathParser.equivalent("sqrt(-1)", to: "sqrt(-1)"))
    }
}
