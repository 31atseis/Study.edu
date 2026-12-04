import SwiftUI

public struct StudyWorkspaceIllustration: View {
    public init() {}

    public var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 28)
                .fill(StudyTint.indigo.color)
                .frame(width: 92, height: 92)
                .rotationEffect(.degrees(-9))

            HStack(spacing: 0) {
                Page()
                    .fill(StudyTint.sky.color)
                    .overlay(
                        VStack(spacing: 6) {
                            Capsule().frame(width: 19, height: 3)
                            Capsule().frame(width: 13, height: 3)
                        }
                        .foregroundColor(StudyBadge.foreground.color)
                    )
                Page()
                    .fill(StudyTint.lime.color)
                    .scaleEffect(x: -1, y: 1)
                    .overlay(
                        Check()
                            .stroke(StudyBadge.foreground.color, style: StrokeStyle(
                                lineWidth: 3, lineCap: .round, lineJoin: .round
                            ))
                            .frame(width: 20, height: 15)
                    )
            }
            .frame(width: 68, height: 47)

            Circle()
                .fill(StudyTint.coral.color)
                .frame(width: 13, height: 13)
                .offset(x: 45, y: -38)
        }
        .frame(width: 112, height: 108)
        .accessibilityHidden(true)
    }

    private struct Page: Shape {
        func path(in rect: CGRect) -> Path {
            let width = rect.width
            let height = rect.height
            var page = Path()
            page.move(to: CGPoint(x: 0, y: 4))
            page.addQuadCurve(to: CGPoint(x: width, y: 11), control: CGPoint(x: width / 2, y: -3))
            page.addLine(to: CGPoint(x: width, y: height))
            page.addQuadCurve(to: CGPoint(x: 0, y: height - 7), control: CGPoint(x: width / 2, y: height - 11))
            page.closeSubpath()
            return page
        }
    }

    private struct Check: Shape {
        func path(in rect: CGRect) -> Path {
            var check = Path()
            check.move(to: CGPoint(x: 2, y: rect.midY))
            check.addLine(to: CGPoint(x: rect.width * 0.39, y: rect.height - 2))
            check.addLine(to: CGPoint(x: rect.width - 2, y: 2))
            return check
        }
    }
}
