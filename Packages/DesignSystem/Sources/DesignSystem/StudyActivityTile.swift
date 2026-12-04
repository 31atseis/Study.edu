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
    private let symbol: Symbol
    private let tint: StudyTint
    private let featured: Bool
    private let action: () -> Void

    @Environment(\.colorScheme) private var scheme

    public init(_ title: String, symbol: Symbol, tint: StudyTint, featured: Bool = false,
                action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.tint = tint
        self.featured = featured
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: StudyTheme.rowSpacing) {
                ActivityGlyph(symbol: symbol)
                    .stroke(StudyBadge.foreground.color, style: StrokeStyle(
                        lineWidth: 1.65, lineCap: .round, lineJoin: .round
                    ))
                    .frame(width: 24, height: 24)
                    .padding(9)
                    .background(RoundedRectangle(cornerRadius: 13).fill(tint.color))
                    .accessibilityHidden(true)
                Text(title)
                    .font(featured ? .title3.weight(.bold) : .body.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .foregroundColor(featured ? StudyBadge.foreground.color : .primary)
            .padding(featured ? 16 : 12)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(RoundedRectangle(cornerRadius: StudyTheme.cornerRadius)
                .fill(featured ? tint.color : StudyTheme.panel(for: scheme)))
            .contentShape(RoundedRectangle(cornerRadius: StudyTheme.cornerRadius))
        }
        .buttonStyle(ActivityPressStyle())
    }

    private struct ActivityPressStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.opacity(configuration.isPressed ? 0.72 : 1)
        }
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
