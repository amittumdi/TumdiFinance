import Foundation

/// How the model's past rankings turned out, each made with earlier data only.
nonisolated struct ModelRecord: Codable, Sendable {
    let decisions: Int
    let firstYear: Int
    let favouredBeatPct: Double
    let avoidedLaggedPct: Double
    /// How often any sector beat the market in the same months.
    let usualBeatPct: Double
    /// Yearly return of the three favoured sectors minus that of holding all of them.
    let extraPerYearPct: Double
}

nonisolated struct ModelView: Codable, Sendable {
    let favoured: [String]
    let avoided: [String]
    let record: ModelRecord
}

/// A small learning model: ridge regression of "did the sector beat the market over the next year"
/// on the sector's own trend and on economic conditions. It ranks sectors; its raw scores are not odds.
nonisolated enum SectorModel {
    static let penalty = 25.0
    private static let horizon = 12
    private static let macroCount = 6
    private static let ownCount = 4
    /// One, the six conditions and the four sector figures.
    private static let width = 1 + 6 + 4

    /// Running totals, so that each past decision can be refitted quickly.
    private nonisolated struct Totals {
        var products: [[[Double]]]
        var targets: [[Double]]
        var macroSum = [Double](repeating: 0, count: 6)
        var macroSquares = [Double](repeating: 0, count: 6)
        var ownSum = [Double](repeating: 0, count: 4)
        var ownSquares = [Double](repeating: 0, count: 4)
        var months = 0

        init(sectors: Int, width: Int) {
            products = Array(repeating: Array(repeating: Array(repeating: 0, count: width), count: width), count: sectors)
            targets = Array(repeating: Array(repeating: 0, count: width), count: sectors)
        }
    }

    static func run(history: MarketHistory, conditions: [[Double]?]) -> ModelView? {
        let count = history.months.count
        let sectors = history.sectorCodes.count
        guard sectors >= 6, count > 240 else { return nil }

        // Logarithmic running sums make returns over any stretch a subtraction.
        var market = [0.0]
        for value in history.marketReturns { market.append(market[market.count - 1] + log(1 + value)) }
        var growth = [[Double](repeating: 0, count: sectors)]
        for row in history.sectorReturns {
            growth.append(zip(growth[growth.count - 1], row).map { $0 + log(1 + $1) })
        }
        func marketLog(_ from: Int, _ to: Int) -> Double { market[to + 1] - market[from + 1] }
        func sectorLog(_ s: Int, _ from: Int, _ to: Int) -> Double { growth[to + 1][s] - growth[from + 1][s] }

        func spread(_ values: [Double]) -> Double {
            let mean = values.reduce(0, +) / Double(values.count)
            return sqrt(values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(values.count - 1))
        }

        var macro = [[Double]?](repeating: nil, count: count)
        var own = [[[Double]]](repeating: [], count: count)
        for i in 60..<count {
            guard let today = conditions[i] else { continue }
            macro[i] = [log(1 + today[0])] + Array(today.dropFirst())
            let marketSwing = spread(Array(history.marketReturns[(i - 11)...i]))
            own[i] = (0..<sectors).map { s -> [Double] in
                return [
                    sectorLog(s, i - 12, i - 1) - marketLog(i - 12, i - 1),
                    sectorLog(s, i - 1, i) - marketLog(i - 1, i),
                    sectorLog(s, i - 60, i) - marketLog(i - 60, i),
                    spread((i - 11...i).map { history.sectorReturns[$0][s] }) / marketSwing
                ]
            }
        }

        func yearReturn(_ s: Int, _ i: Int) -> Double { exp(sectorLog(s, i, i + horizon)) - 1 }
        func beatMarket(_ s: Int, _ i: Int) -> Bool { sectorLog(s, i, i + horizon) > marketLog(i, i + horizon) }

        var totals = Totals(sectors: sectors, width: width)
        var next = 0

        /// Scores for month `i`, learned only from years that had ended by then.
        func scores(at i: Int) -> [Double]? {
            while next + horizon <= i {
                if let m = macro[next] {
                    totals.months += 1
                    for j in 0..<macroCount {
                        totals.macroSum[j] += m[j]
                        totals.macroSquares[j] += m[j] * m[j]
                    }
                    for s in 0..<sectors {
                        let v: [Double] = [1.0] + m + own[next][s]
                        let y: Double = beatMarket(s, next) ? 1 : 0
                        for a in 0..<width {
                            totals.targets[s][a] += v[a] * y
                            for b in 0..<width { totals.products[s][a][b] += v[a] * v[b] }
                        }
                        for j in 0..<ownCount {
                            totals.ownSum[j] += own[next][s][j]
                            totals.ownSquares[j] += own[next][s][j] * own[next][s][j]
                        }
                    }
                }
                next += 1
            }
            guard totals.months >= 120, let today = macro[i] else { return nil }

            // Rescale every figure to average 0 and spread 1, using the training months only.
            var scale = Array(repeating: Array(repeating: 0.0, count: width), count: width)
            for a in 0..<width { scale[a][a] = 1 }
            let n = Double(totals.months)
            for j in 0..<macroCount {
                let mean = totals.macroSum[j] / n
                let deviation = sqrt(max(totals.macroSquares[j] / n - mean * mean, 1e-12))
                scale[1 + j][1 + j] = 1 / deviation
                scale[1 + j][0] = -mean / deviation
            }
            for j in 0..<ownCount {
                let mean = totals.ownSum[j] / (n * Double(sectors))
                let deviation = sqrt(max(totals.ownSquares[j] / (n * Double(sectors)) - mean * mean, 1e-12))
                let at = 1 + macroCount + j
                scale[at][at] = 1 / deviation
                scale[at][0] = -mean / deviation
            }
            func rescaled(_ v: [Double]) -> [Double] {
                var result = [Double](repeating: 0, count: width)
                for a in 0..<width {
                    for k in 0..<width where scale[a][k] != 0 { result[a] += scale[a][k] * v[k] }
                }
                return result
            }

            // Unknowns: per sector a level plus its own reaction to each of the six conditions,
            // then four shared trend weights and a base value. This order keeps the solving fast.
            let block = 1 + macroCount
            let shared = block * sectors
            let size = shared + ownCount + 1
            var matrix = Array(repeating: Array(repeating: 0.0, count: size), count: size)
            var right = Array(repeating: 0.0, count: size)
            // Every weight is held back a little, except the base value.
            for a in 0..<(size - 1) { matrix[a][a] = penalty }

            var layout: [[(unknown: Int, figure: Int)]] = []
            for s in 0..<sectors {
                var pairs: [(unknown: Int, figure: Int)] = [(size - 1, 0), (block * s, 0)]
                for k in 0..<ownCount { pairs.append((shared + k, 1 + macroCount + k)) }
                for j in 0..<macroCount { pairs.append((block * s + 1 + j, 1 + j)) }
                layout.append(pairs)

                var left = Array(repeating: Array(repeating: 0.0, count: width), count: width)
                var standard = left
                for a in 0..<width {
                    for b in 0..<width {
                        for k in 0..<width { left[a][b] += scale[a][k] * totals.products[s][k][b] }
                    }
                }
                for a in 0..<width {
                    for b in 0..<width {
                        for k in 0..<width { standard[a][b] += left[a][k] * scale[b][k] }
                    }
                }
                let target = rescaled(totals.targets[s])
                for first in pairs {
                    right[first.unknown] += target[first.figure]
                    for second in pairs {
                        matrix[first.unknown][second.unknown] += standard[first.figure][second.figure]
                    }
                }
            }

            guard let weights = solve(matrix, right) else { return nil }
            return (0..<sectors).map { s in
                let u = rescaled([1] + today + own[i][s])
                return layout[s].reduce(0) { $0 + weights[$1.unknown] * u[$1.figure] }
            }
        }

        func ranked(_ values: [Double]) -> [Int] {
            values.indices.sorted { values[$0] != values[$1] ? values[$0] > values[$1] : $0 < $1 }
        }

        // Replay a decision at every quarter end since 1975, so that no single month flatters the result.
        var favouredBeat = 0, avoidedLagged = 0, cases = 0, beats = 0, decisions = 0
        var extra = 0.0
        var firstYear = 0
        for i in 0..<count where history.months[i] >= 197500 && (history.months[i] % 100) % 3 == 0 {
            guard i + horizon < count, macro[i] != nil, let values = scores(at: i) else { continue }
            let order = ranked(values)
            decisions += 1
            if firstYear == 0 { firstYear = history.months[i] / 100 }
            favouredBeat += order.prefix(3).filter { beatMarket($0, i) }.count
            avoidedLagged += order.suffix(3).filter { !beatMarket($0, i) }.count
            cases += sectors
            beats += (0..<sectors).filter { beatMarket($0, i) }.count
            let favoured = order.prefix(3).reduce(0) { $0 + yearReturn($1, i) } / 3
            let all = (0..<sectors).reduce(0) { $0 + yearReturn($1, i) } / Double(sectors)
            extra += favoured - all
        }

        guard decisions > 0, let latest = macro.lastIndex(where: { $0 != nil }),
              let values = scores(at: latest) else { return nil }
        let order = ranked(values)
        return ModelView(
            favoured: order.prefix(3).map { history.sectorCodes[$0] },
            avoided: order.suffix(3).reversed().map { history.sectorCodes[$0] },
            record: ModelRecord(
                decisions: decisions, firstYear: firstYear,
                favouredBeatPct: Double(favouredBeat) / Double(decisions * 3) * 100,
                avoidedLaggedPct: Double(avoidedLagged) / Double(decisions * 3) * 100,
                usualBeatPct: Double(beats) / Double(cases) * 100,
                extraPerYearPct: extra / Double(decisions) * 100))
    }

    /// Gaussian elimination. Rows are swapped only for a zero pivot, which keeps the empty parts empty.
    static func solve(_ matrix: [[Double]], _ right: [Double]) -> [Double]? {
        var a = matrix
        var b = right
        let n = b.count
        for column in 0..<n {
            if abs(a[column][column]) <= 1e-10 {
                guard let pivot = (column..<n).first(where: { abs(a[$0][column]) > 1e-10 }) else { return nil }
                a.swapAt(column, pivot)
                b.swapAt(column, pivot)
            }
            let pivotRow = a[column]
            let filled = (column..<n).filter { pivotRow[$0] != 0 }
            for row in (column + 1)..<n where a[row][column] != 0 {
                let factor = a[row][column] / pivotRow[column]
                for k in filled { a[row][k] -= factor * pivotRow[k] }
                b[row] -= factor * b[column]
            }
        }
        var x = Array(repeating: 0.0, count: n)
        for row in stride(from: n - 1, through: 0, by: -1) {
            var sum = b[row]
            for k in (row + 1)..<n { sum -= a[row][k] * x[k] }
            x[row] = sum / a[row][row]
        }
        return x
    }
}
