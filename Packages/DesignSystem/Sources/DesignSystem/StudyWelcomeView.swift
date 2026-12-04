import SwiftUI

public struct StudyWelcomeView: View {
    private let canCreateSubject: Bool
    private let createSubject: () -> Void
    private let subjectCount: Int?
    private let openPlan: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.sizeCategory) private var sizeCategory
    @ScaledMetric(relativeTo: .largeTitle) private var titleSize: CGFloat = 66

    public init(canCreateSubject: Bool, subjectCount: Int?, openPlan: @escaping () -> Void,
                createSubject: @escaping () -> Void) {
        self.canCreateSubject = canCreateSubject
        self.createSubject = createSubject
        self.subjectCount = subjectCount
        self.openPlan = openPlan
    }

    public var body: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width >= 650 && !sizeCategory.isAccessibilityCategory
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    Text("Study")
                        .font(.system(.title2, design: .monospaced).weight(.bold))

                    if wide {
                        HStack(spacing: 30) {
                            introduction
                            artwork
                                .scaleEffect(1.7)
                                .frame(width: 205, height: 190)
                        }
                    } else {
                        introduction
                        if !sizeCategory.isAccessibilityCategory {
                            artwork
                                .frame(maxWidth: .infinity, alignment: .trailing)
                        }
                    }
                    if let subjectCount, subjectCount > 0 {
                        StudyActivityTile("Учебный план", description: "Дневная цель и прогресс по темам",
                                          detail: "Предметов: \(subjectCount)", symbol: .rhythm,
                                          tint: .violet, action: openPlan)
                    }
                }
                .padding(wide ? 40 : 24)
                .frame(maxWidth: 920)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height, alignment: .topLeading)
                .foregroundColor(Color(red: 0.10, green: 0.08, blue: 0.14))
            }
            .background(backdrop)
        }
    }

    @ViewBuilder
    private var artwork: some View {
        if #available(macOS 12, *), !reduceMotion, scenePhase == .active {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                let phase = context.date.timeIntervalSinceReferenceDate * (2 * Double.pi / 6)
                StudyWorkspaceIllustration()
                    .rotationEffect(.degrees(cos(phase) * 3))
                    .offset(y: sin(phase) * 7)
            }
        } else {
            StudyWorkspaceIllustration()
        }
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Время\nучиться.")
                .font(.system(size: titleSize, weight: .black))
                .tracking(-titleSize * 0.045)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text("Выбери предмет, чтобы открыть материалы или начать практику.")
                .fixedSize(horizontal: false, vertical: true)

            Button(action: createSubject) {
                Label("Создать предмет", systemImage: "plus")
                    .font(.body.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundColor(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .frame(minHeight: 44)
                    .background(Capsule().fill(Color(red: 0.13, green: 0.10, blue: 0.18)))
            }
            .buttonStyle(PlainButtonStyle())
            .opacity(canCreateSubject ? 1 : 0.48)
            .disabled(!canCreateSubject)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var backdrop: some View {
        LinearGradient(
            gradient: Gradient(colors: [
                Color(red: 0.79, green: 0.88, blue: 0.99),
                Color(red: 0.92, green: 0.81, blue: 0.96),
                Color(red: 0.98, green: 0.78, blue: 0.68)
            ]),
            startPoint: .topTrailing, endPoint: .bottomLeading
        )
        .accessibilityHidden(true)
    }
}
