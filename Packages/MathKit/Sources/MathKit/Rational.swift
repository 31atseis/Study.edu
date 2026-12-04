import Foundation

public struct Rational: Equatable, Hashable, CustomStringConvertible {
    public let numerator: Int
    public let denominator: Int

    public init?(_ numerator: Int, _ denominator: Int = 1) {
        guard denominator != 0 else { return nil }
        let divisor = Self.gcd(numerator.magnitude, denominator.magnitude)
        if divisor == Int.min.magnitude {
            // Both are multiples of 2⁶³, so the reduced denominator is one.
            self.numerator = numerator == 0 ? 0 : 1
            self.denominator = 1
            return
        }
        let reducedNumerator = numerator / Int(divisor)
        let reducedDenominator = denominator / Int(divisor)
        guard reducedDenominator != .min else { return nil }
        if reducedDenominator < 0 {
            guard reducedNumerator != .min else { return nil }
            self.numerator = -reducedNumerator
            self.denominator = -reducedDenominator
        } else {
            self.numerator = reducedNumerator
            self.denominator = reducedDenominator
        }
    }

    public var description: String {
        denominator == 1 ? String(numerator) : "\(numerator)/\(denominator)"
    }

    public var doubleValue: Double { Double(numerator) / Double(denominator) }

    public func adding(_ other: Rational) -> Rational? { combining(other, subtract: false) }
    public func subtracting(_ other: Rational) -> Rational? { combining(other, subtract: true) }

    public func multiplying(_ other: Rational) -> Rational? {
        let left = Int(Self.gcd(numerator.magnitude, UInt(other.denominator)))
        let right = Int(Self.gcd(other.numerator.magnitude, UInt(denominator)))
        guard let n = Self.product(numerator / left, other.numerator / right),
              let d = Self.product(denominator / right, other.denominator / left) else { return nil }
        return Rational(n, d)
    }

    public func dividing(by other: Rational) -> Rational? {
        guard other.numerator != 0 else { return nil }
        if numerator == 0 { return Rational(0) }
        let common = Self.gcd(numerator.magnitude, other.numerator.magnitude)
        if common == Int.min.magnitude { return Rational(other.denominator, denominator) }
        let left = Int(common)
        let right = Int(Self.gcd(UInt(other.denominator), UInt(denominator)))
        guard let n = Self.product(numerator / left, other.denominator / right),
              let d = Self.product(denominator / right, other.numerator / left) else { return nil }
        return Rational(n, d)
    }

    public func raised(to exponent: Int) -> Rational? {
        guard exponent != .min, let one = Rational(1) else { return nil }
        let base: Rational?
        if exponent < 0 { base = one.dividing(by: self) } else { base = self }
        guard var factor = base else { return nil }
        var result = one
        var remaining = abs(exponent)
        while remaining != 0 {
            if remaining % 2 == 1 {
                guard let next = result.multiplying(factor) else { return nil }
                result = next
            }
            remaining /= 2
            if remaining != 0 {
                guard let next = factor.multiplying(factor) else { return nil }
                factor = next
            }
        }
        return result
    }

    private func combining(_ other: Rational, subtract: Bool) -> Rational? {
        let gcd = Int(Self.gcd(UInt(denominator), UInt(other.denominator)))
        guard let a = Self.product(numerator, other.denominator / gcd),
              let b = Self.product(other.numerator, denominator / gcd) else { return nil }
        let (sum, overflow) = subtract ? a.subtractingReportingOverflow(b) : a.addingReportingOverflow(b)
        guard !overflow else { return nil }
        let secondGCD = Int(Self.gcd(sum.magnitude, UInt(gcd)))
        guard let d = Self.product(denominator / gcd, other.denominator / secondGCD) else { return nil }
        return Rational(sum / secondGCD, d)
    }

    private static func gcd(_ x: UInt, _ y: UInt) -> UInt {
        var a = x
        var b = y
        while b != 0 {
            (a, b) = (b, a % b)
        }
        return a
    }

    private static func product(_ a: Int, _ b: Int) -> Int? {
        let (result, overflow) = a.multipliedReportingOverflow(by: b)
        return overflow ? nil : result
    }
}
