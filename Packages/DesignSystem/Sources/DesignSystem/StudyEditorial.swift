import SwiftUI

public enum StudyMotion {
    public static let navigation = Animation.spring(response: 0.46, dampingFraction: 0.86)
    public static let interaction = Animation.spring(response: 0.29, dampingFraction: 0.84)

    static func entrance(_ index: Int) -> Animation {
        navigation.delay(Double(min(max(index, 0), 5)) * 0.065)
    }
}

public extension View {
    func studyEntrance(_ index: Int) -> some View {
        modifier(StudyEntrance(index: index))
    }
}

private struct StudyEntrance: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var entered = false
    let index: Int

    func body(content: Content) -> some View {
        let visible = entered || reduceMotion
        content
            .mask(Rectangle().scaleEffect(x: 1, y: visible ? 1 : 0.76, anchor: .top))
            .opacity(visible ? 1 : 0)
            .offset(y: visible ? 0 : 14)
            .onAppear {
                withAnimation(reduceMotion ? nil : StudyMotion.entrance(index)) { entered = true }
            }
    }
}

public struct StudyAtmosphere: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    let tint: StudyTint

    public init(tint: StudyTint) { self.tint = tint }

    public var body: some View {
        GeometryReader { geometry in
            if #available(macOS 12, *), !reduceMotion, scenePhase == .active {
                TimelineView(.animation(minimumInterval: 1.0 / 15.0)) { context in
                    let phase = context.date.timeIntervalSinceReferenceDate * (2 * Double.pi / 30)
                    light(width: geometry.size.width, phase: sin(phase))
                }
            } else {
                light(width: geometry.size.width, phase: 0)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func light(width: CGFloat, phase: Double) -> some View {
        RadialGradient(
            gradient: Gradient(colors: [tint.color.opacity(scheme == .dark ? 0.19 : 0.50), .clear]),
            center: UnitPoint(x: 0.87 + phase * 0.07, y: 0.18 + phase * 0.10),
            startRadius: 8, endRadius: min(460, max(180, width * 0.64))
        )
    }
}

public struct StudyProgressOrbit: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var presented = false
    let completed: Int
    let correct: Int
    let tint: StudyTint

    public init(completed: Int, correct: Int, tint: StudyTint) {
        self.completed = completed
        self.correct = correct
        self.tint = tint
    }

    public var body: some View {
        let fraction = completed > 0 ? min(1, max(0, Double(correct) / Double(completed))) : 0

        HStack(spacing: 17) {
            ZStack {
                Circle().stroke(Color.primary.opacity(0.13), lineWidth: 3)
                Circle().trim(from: 0, to: presented || reduceMotion ? fraction : 0)
                    .stroke(tint.color, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(completed > 0 ? "\(Int((fraction * 100).rounded()))%" : "—")
                    .font(.system(.caption, design: .monospaced).weight(.bold))
            }
            .frame(width: 63, height: 63)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text("Результат практики").font(.headline)
                Text(completed > 0 ? "Верно: \(correct) из \(completed)" : "Пока нет завершённых задач")
                    .font(.subheadline).foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
        .onAppear { withAnimation(reduceMotion ? nil : StudyMotion.navigation) { presented = true } }
        .animation(reduceMotion ? nil : StudyMotion.navigation, value: fraction)
    }
}
