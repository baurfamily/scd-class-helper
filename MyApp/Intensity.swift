import SwiftUI

/// How many bars of each phrase each couple is active, parsed from strings like "800 888 440 888".
nonisolated struct IntensityProfile: Equatable {
    /// phrases[phrase][couple] = active bars
    let phrases: [[Int]]

    init?(_ text: String) {
        let groups = text.split(whereSeparator: { $0 == "/" || $0.isWhitespace })
        let parsed = groups.map { $0.compactMap { $0.wholeNumberValue } }.filter { !$0.isEmpty }
        guard parsed.count >= 2, let width = parsed.first?.count, parsed.allSatisfy({ $0.count == width }) else { return nil }
        phrases = parsed
    }

    var couples: Int { phrases.first?.count ?? 0 }
    /// Share of the dance's bars in which the given couple is active, as a rounded percentage.
    func percent(couple: Int, bars: Int) -> Int {
        let phraseBars = bars > 0 ? max(1, bars / phrases.count) : 8
        let active = phrases.reduce(0) { $0 + (couple < $1.count ? min($1[couple], phraseBars) : 0) }
        return Int((Double(active) / Double(phrases.count * phraseBars) * 100).rounded())
    }
    var maxValue: Int { max(8, phrases.flatMap { $0 }.max() ?? 8) }
}

/// Standard demonstration colours: 1st red, 2nd blue, 3rd green, 4th yellow.
enum CoupleColor {
    static func color(_ index: Int) -> Color {
        let palette: [Color] = [.red, .blue, .green, .yellow, .orange, .purple, .pink, .teal]
        return palette[index % palette.count]
    }

    static func name(_ index: Int) -> String {
        let ordinals = ["1st", "2nd", "3rd", "4th", "5th", "6th", "7th", "8th"]
        return index < ordinals.count ? ordinals[index] : "\(index + 1)th"
    }
}

struct IntensityView: View {
    let title: String
    let bars: Int
    let profile: IntensityProfile
    let perTurn: Int
    let wholeDance: Int

    @State private var selectedCouple = 0
    // Starts on "Whole dance", the second of the two totals when both exist.
    @State private var selectedTotal = 1

    var body: some View {
        GeometryReader { proxy in
            let landscape = proxy.size.width > proxy.size.height
            Group {
                if landscape {
                    HStack(alignment: .top, spacing: 24) {
                        percentages(vertical: true)
                            .frame(width: 170)
                        chartArea
                    }
                } else {
                    VStack(alignment: .leading, spacing: 16) {
                        percentages(vertical: false)
                        chartArea
                    }
                }
            }
            .padding()
        }
        // A scroll view gives the first load the same top inset as later ones.
        .containerRelativeFrame([.horizontal, .vertical])
        .scrollWrapped()
        .navigationTitle(title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private var totals: [(title: String, percent: Int)] {
        var result: [(title: String, percent: Int)] = []
        if perTurn >= 0 { result.append(("1st turn", perTurn)) }
        if wholeDance >= 0 { result.append(("Whole dance", wholeDance)) }
        return result
    }

    private func percentages(vertical: Bool) -> some View {
        let layout = vertical ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            PercentageCard(
                compact: vertical,
                title: "\(CoupleColor.name(selectedCouple)) couple",
                percent: profile.percent(couple: selectedCouple, bars: bars),
                tint: CoupleColor.color(selectedCouple),
                cycles: profile.couples > 1
            )
            .onTapGesture { selectedCouple = (selectedCouple + 1) % profile.couples }
            if !totals.isEmpty {
                let total = totals[selectedTotal % totals.count]
                PercentageCard(compact: vertical, title: total.title, percent: total.percent, cycles: totals.count > 1)
                    .onTapGesture { selectedTotal = (selectedTotal + 1) % totals.count }
            }
        }
        .frame(height: vertical ? nil : 150)
    }

    private var chartArea: some View {
        VStack(alignment: .leading, spacing: 12) {
            IsometricIntensityChart(bars: bars, profile: profile)
                .frame(maxWidth: .infinity, minHeight: 240, maxHeight: .infinity)
            HStack(spacing: 16) {
                ForEach(0..<profile.couples, id: \.self) { couple in
                    Label(CoupleColor.name(couple), systemImage: "square.fill")
                        .foregroundStyle(CoupleColor.color(couple))
                        .font(.caption)
                }
            }
            Text("Height is how many bars each couple is active in a phrase.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// A titled donut with the percentage in its centre.
private struct PercentageCard: View {
    /// Compact cards put the title on the left, rotated, and the donut on the right.
    let compact: Bool
    let title: String
    let percent: Int
    var tint: Color = .primary
    var cycles = false

    private var titleLabel: some View {
        HStack(spacing: 4) {
            Text(title).lineLimit(compact ? 2 : 1).minimumScaleFactor(0.6).multilineTextAlignment(.center)
            if cycles { Image(systemName: "arrow.triangle.2.circlepath") }
        }
        .font((compact ? Font.footnote : Font.subheadline).weight(.semibold)).foregroundStyle(.secondary)
    }

    private var donut: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            ZStack {
                Circle().stroke(tint.opacity(0.15), lineWidth: side * 0.11)
                Circle()
                    .trim(from: 0, to: CGFloat(min(max(percent, 0), 100)) / 100)
                    .stroke(tint, style: StrokeStyle(lineWidth: side * 0.11, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(percent)%").font(.system(size: side * 0.26, weight: .bold)).monospacedDigit()
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: compact ? .infinity : 110, maxHeight: compact ? .infinity : 110)
    }

    var body: some View {
        Group {
            if compact {
                HStack(spacing: 4) {
                    // Rotated title is laid out to the card's height so it wraps instead of overflowing.
                    Color.clear.frame(width: 34)
                        .overlay(GeometryReader { proxy in
                            titleLabel
                                .frame(width: proxy.size.height, height: proxy.size.width)
                                .rotationEffect(.degrees(-90))
                                .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                        })
                    donut
                }
            } else {
                VStack(spacing: 6) {
                    titleLabel
                    donut
                }
            }
        }
        .padding(compact ? 6 : 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(RoundedRectangle(cornerRadius: 12))
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
    }
}

/// Isometric block chart: bars run along one axis, each couple gets its own lane, height is active bars.
private struct IsometricIntensityChart: View {
    let bars: Int
    let profile: IntensityProfile

    private let laneWidth = 4.0
    private let laneGap = 4.0

    private func laneOffset(_ couple: Int) -> Double {
        Double(profile.couples - 1 - couple) * (laneWidth + laneGap)
    }

    var body: some View {
        Canvas { context, size in
            let phraseCount = profile.phrases.count
            let phraseBars = Double(max(1, bars / max(1, phraseCount)))
            let totalBars = phraseBars * Double(phraseCount)
            let maxHeight = Double(profile.maxValue)
            let depth = Double(profile.couples) * (laneWidth + laneGap) - laneGap
            let heightScale = 1.0

            func project(_ x: Double, _ d: Double, _ z: Double) -> CGPoint {
                CGPoint(x: (x - d) * 0.866, y: (x + d) * 0.5 - z * heightScale)
            }

            // Fit the projected bounds into the canvas.
            let corners = [
                project(0, 0, maxHeight), project(totalBars, 0, maxHeight),
                project(0, depth + 3, 0), project(totalBars, depth + 3, 0),
                project(totalBars + 4, depth / 2, 0),
            ]
            let minX = corners.map(\.x).min() ?? 0, maxX = corners.map(\.x).max() ?? 1
            let minY = corners.map(\.y).min() ?? 0, maxY = corners.map(\.y).max() ?? 1
            let pad = 24.0
            let scale = min((size.width - pad * 2) / (maxX - minX), (size.height - pad * 2) / (maxY - minY))
            let originX = (size.width - (maxX - minX) * scale) / 2 - minX * scale
            let originY = (size.height - (maxY - minY) * scale) / 2 - minY * scale

            func point(_ x: Double, _ d: Double, _ z: Double) -> CGPoint {
                let p = project(x, d, z)
                return CGPoint(x: originX + p.x * scale, y: originY + p.y * scale)
            }
            func polygon(_ pts: [CGPoint]) -> Path {
                var path = Path()
                path.move(to: pts[0])
                pts.dropFirst().forEach { path.addLine(to: $0) }
                path.closeSubpath()
                return path
            }

            struct Block { let phrase: Int; let couple: Int; let height: Double }
            var blocks: [Block] = []
            for (phrase, values) in profile.phrases.enumerated() {
                for (couple, value) in values.enumerated() {
                    blocks.append(Block(phrase: phrase, couple: couple, height: Double(value)))
                }
            }

            // Alternating bands mark each phrase on the ground.
            for phrase in 0..<phraseCount where phrase.isMultiple(of: 2) {
                let x0 = Double(phrase) * phraseBars, x1 = x0 + phraseBars
                let band = polygon([point(x0, 0, 0), point(x1, 0, 0), point(x1, depth, 0), point(x0, depth, 0)])
                context.fill(band, with: .color(.gray.opacity(0.18)))
            }

            // Floor tiles show every slot, including inactive ones.
            for block in blocks {
                let x0 = Double(block.phrase) * phraseBars, x1 = x0 + phraseBars
                let d0 = laneOffset(block.couple), d1 = d0 + laneWidth
                let floor = polygon([point(x0, d0, 0), point(x1, d0, 0), point(x1, d1, 0), point(x0, d1, 0)])
                context.fill(floor, with: .color(CoupleColor.color(block.couple).opacity(0.12)))
                context.stroke(floor, with: .color(CoupleColor.color(block.couple).opacity(0.5)), lineWidth: 0.5)
            }

            // Painter's algorithm: nearer blocks (larger x + d) last.
            let ordered = blocks.filter { $0.height > 0 }.sorted {
                let a = (Double($0.phrase) + 0.5) * phraseBars + laneOffset($0.couple)
                let b = (Double($1.phrase) + 0.5) * phraseBars + laneOffset($1.couple)
                return a < b
            }
            for block in ordered {
                let x0 = Double(block.phrase) * phraseBars, x1 = x0 + phraseBars
                let d0 = laneOffset(block.couple), d1 = d0 + laneWidth
                let h = block.height
                let color = CoupleColor.color(block.couple)

                let top = polygon([point(x0, d0, h), point(x1, d0, h), point(x1, d1, h), point(x0, d1, h)])
                let end = polygon([point(x1, d0, 0), point(x1, d1, 0), point(x1, d1, h), point(x1, d0, h)])
                let front = polygon([point(x0, d1, 0), point(x1, d1, 0), point(x1, d1, h), point(x0, d1, h)])

                context.fill(front, with: .color(color))
                context.fill(front, with: .color(.black.opacity(0.3)))
                context.fill(end, with: .color(color))
                context.fill(end, with: .color(.black.opacity(0.15)))
                context.fill(top, with: .color(color))
                for face in [top, end, front] {
                    context.stroke(face, with: .color(.black.opacity(0.45)), lineWidth: 0.75)
                }
                let label = point((x0 + x1) / 2, (d0 + d1) / 2, h)
                context.draw(Text("\(Int(h))").font(.caption2.bold()).foregroundStyle(.black.opacity(0.8)), at: label)
            }


            // Bar numbers along the near edge, couple names in front of the lanes' ends.
            let axisD = depth + 2
            for phrase in 0...phraseCount {
                let bar = phrase * Int(phraseBars)
                context.draw(Text(phrase == phraseCount ? "\(bar)" : "\(bar + 1)").font(.caption2).foregroundStyle(.secondary),
                             at: point(Double(bar), axisD, 0))
            }
            for couple in 0..<profile.couples {
                let centre = laneOffset(couple) + laneWidth / 2
                context.draw(Text(CoupleColor.name(couple)).font(.caption2.bold()).foregroundStyle(CoupleColor.color(couple)),
                             at: point(totalBars + 2.5, centre, 0))
            }
        }
    }
}

enum IntensitySummary {
    static func text(perTurn: Int, wholeDance: Int) -> String {
        var parts: [String] = []
        if perTurn >= 0 { parts.append("\(perTurn)% (1 turn)") }
        if wholeDance >= 0 { parts.append("\(wholeDance)% (whole dance)") }
        return parts.joined(separator: ", ")
    }
}

private extension View {
    func scrollWrapped() -> some View {
        ScrollView { self }
    }
}
