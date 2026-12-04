public struct IntegerMatrix: Equatable {
    public let rows: [[Int]]
    public let columnCount: Int

    public init?(_ rows: [[Int]]) {
        guard let columns = rows.first?.count, columns > 0,
              rows.allSatisfy({ $0.count == columns }) else { return nil }
        self.rows = rows
        self.columnCount = columns
    }

    public func multiplied(by other: IntegerMatrix) -> IntegerMatrix? {
        guard columnCount == other.rows.count else { return nil }
        let columns = (0..<other.columnCount).map { j in other.rows.map { $0[j] } }
        var result: [[Int]] = []
        for row in rows {
            var output: [Int] = []
            for column in columns {
                guard let value = dot(row, column) else { return nil }
                output.append(value)
            }
            result.append(output)
        }
        return IntegerMatrix(result)
    }

    public func applied(to vector: [Int]) -> [Int]? {
        guard vector.count == columnCount else { return nil }
        var result: [Int] = []
        for row in rows {
            guard let value = dot(row, vector) else { return nil }
            result.append(value)
        }
        return result
    }

    public var determinant: Int? {
        guard rows.count == columnCount else { return nil }
        var matrix = rows
        var divisor = 1
        var sign = 1
        // Bareiss elimination keeps every update integral.
        for k in 0..<(rows.count - 1) {
            guard let pivotRow = (k..<rows.count).first(where: { matrix[$0][k] != 0 }) else { return 0 }
            if pivotRow != k {
                matrix.swapAt(k, pivotRow)
                sign = -sign
            }
            let pivot = matrix[k][k]
            for i in (k + 1)..<rows.count {
                for j in (k + 1)..<rows.count {
                    let (first, firstOverflow) = matrix[i][j].multipliedReportingOverflow(by: pivot)
                    let (second, secondOverflow) = matrix[i][k].multipliedReportingOverflow(by: matrix[k][j])
                    let (value, differenceOverflow) = first.subtractingReportingOverflow(second)
                    let (quotient, divisionOverflow) = value.dividedReportingOverflow(by: divisor)
                    guard !firstOverflow, !secondOverflow, !differenceOverflow, !divisionOverflow else { return nil }
                    matrix[i][j] = quotient
                }
            }
            divisor = pivot
        }
        let (value, overflow) = matrix[rows.count - 1][columnCount - 1].multipliedReportingOverflow(by: sign)
        return overflow ? nil : value
    }

    private func dot(_ lhs: [Int], _ rhs: [Int]) -> Int? {
        var sum = 0
        for (a, b) in zip(lhs, rhs) {
            let (product, productOverflow) = a.multipliedReportingOverflow(by: b)
            let (total, totalOverflow) = sum.addingReportingOverflow(product)
            guard !productOverflow, !totalOverflow else { return nil }
            sum = total
        }
        return sum
    }
}
