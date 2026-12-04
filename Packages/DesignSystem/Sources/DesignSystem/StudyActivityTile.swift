import SwiftUI

public struct StudyActivityTile: View {
    public enum Symbol: Sendable {
        case practice, materials, bank, proof, rhythm, audio, security

        var strokes: [[CGPoint]] {
            let lines: [[(CGFloat, CGFloat)]]
            switch self {
            case .practice:
                lines = [[(7, 17), (8, 12), (16, 4), (20, 8), (12, 16), (7, 17)],
                         [(6, 21), (19, 21)], [(14, 6), (18, 10)]]
            case .materials:
                lines = [[(12, 7), (8, 4), (3, 4), (3, 18), (8, 18), (12, 21),
                          (16, 18), (21, 18), (21, 4), (16, 4), (12, 7), (12, 21)]]
            case .bank:
                lines = [[(5, 6), (19, 6), (22, 14), (22, 20), (2, 20), (2, 14), (5, 6)],
                         [(2, 14), (8, 14), (9, 17), (15, 17), (16, 14), (22, 14)], [(8, 10), (16, 10)]]
            case .proof:
                lines = [[(6, 3), (15, 3), (19, 7), (19, 21), (6, 21), (6, 3)],
                         [(15, 3), (15, 8), (19, 8)], [(9, 14), (11, 16), (16, 11)]]
            case .rhythm:
                lines = [[(3, 20), (21, 20)], [(6, 16), (6, 12)], [(12, 16), (12, 8)],
                         [(18, 16), (18, 4)]]
            case .audio:
                lines = [[(3, 15), (3, 11), (5, 6), (9, 3), (15, 3), (19, 6), (21, 11), (21, 15)],
                         [(3, 13), (7, 13), (7, 20), (4, 20), (3, 18), (3, 13)],
                         [(21, 13), (17, 13), (17, 20), (20, 20), (21, 18), (21, 13)]]
            case .security:
                lines = [[(12, 2), (21, 6), (20, 14), (17, 18), (12, 22), (7, 18), (4, 14), (3, 6), (12, 2)],
                         [(8, 12), (11, 15), (16, 9)]]
            }
            return lines.map { line in line.map { CGPoint(x: $0.0, y: $0.1) } }
        }
    }

    private let title: String
    private let description: String
    private let detail: String?
    private let symbol: Symbol
    private let tint: StudyTint
    private let featured: Bool
    private let action: () -> Void

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false

    public init(_ title: String, description: String, detail: String? = nil, symbol: Symbol, tint: StudyTint, featured: Bool = false,
                action: @escaping () -> Void) {
        self.title = title
        self.description = description
        self.detail = detail
        self.symbol = symbol
        self.tint = tint
        self.featured = featured
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center, spacing: 12) {
                    ActivityGlyph(symbol: symbol)
                        .stroke(StudyTheme.accent(for: scheme), style: StrokeStyle(
                            lineWidth: 1.6, lineCap: .round, lineJoin: .round
                        ))
                        .frame(width: 21, height: 21)
                        .accessibilityHidden(true)
                    Text(title)
                        .font(featured ? .largeTitle.weight(.black) : .title3.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                        .foregroundColor(.primary)
                    Spacer(minLength: 4)
                    Image(systemName: "arrow.up.right")
                        .foregroundColor(.secondary)
                        .offset(x: hovered && !reduceMotion ? 3 : 0, y: hovered && !reduceMotion ? -3 : 0)
                        .accessibilityHidden(true)
                }
                Text(description)
                    .font(.subheadline).foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 33)
                if let detail {
                    Text(detail).font(.system(.caption, design: .monospaced))
                        .foregroundColor(.secondary)
                        .padding(.leading, 33)
                }
            }
            .padding(.vertical, featured ? 19 : 12)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(Rectangle().fill(hovered ? tint.color : Color.primary.opacity(0.13)).frame(height: 1),
                        alignment: .bottom)
            .contentShape(Rectangle())
        }
        .buttonStyle(StudyPressStyle())
        #if os(macOS)
        .onHover { hovered = $0 }
        #endif
        .animation(reduceMotion ? nil : StudyMotion.interaction, value: hovered)
        .accessibilityElement(children: .combine)
    }

    private struct ActivityGlyph: Shape {
        let symbol: Symbol

        func path(in rect: CGRect) -> Path {
            let scale = min(rect.width, rect.height) / 24
            var path = Path()
            for line in symbol.strokes {
                path.addLines(line.map { CGPoint(x: rect.minX + $0.x * scale, y: rect.minY + $0.y * scale) })
            }
            return path
        }
    }
}
