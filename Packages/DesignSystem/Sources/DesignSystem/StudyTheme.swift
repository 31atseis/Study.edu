import SwiftUI

public enum StudyTheme {
    public static let rowSpacing: CGFloat = 12
    public static let cardPadding: CGFloat = 24
    public static let cornerRadius: CGFloat = 22

    public static let ink = StudyRGB(0xF1E9E8).color
    public static let muted = StudyRGB(0xA99CA3).color
    public static let wine = StudyRGB(0x54152D).color
    public static let garnet = StudyRGB(0x862C49).color

    public static func accent(for scheme: ColorScheme) -> Color {
        StudyRGB(scheme == .dark ? 0xB77A90 : 0x862C49).color
    }

    public static func canvas(for scheme: ColorScheme) -> Color {
        StudyRGB(0x100D10).color
    }

    public static func panel(for scheme: ColorScheme) -> Color {
        StudyRGB(0x21191E).color
    }
}

public enum StudyTint: CaseIterable {
    case coral, amber, lime, teal, sky, indigo, violet, rose

    public var color: Color { rgb.color }

    var rgb: StudyRGB {
        switch self {
        case .coral: return StudyRGB(0xD4A09F)
        case .amber: return StudyRGB(0xCAA395)
        case .lime: return StudyRGB(0xC8B0A3)
        case .teal: return StudyRGB(0xAFA9A7)
        case .sky: return StudyRGB(0xC1A5AD)
        case .indigo: return StudyRGB(0xD1A8B6)
        case .violet: return StudyRGB(0xCBA0B2)
        case .rose: return StudyRGB(0xD9B3BD)
        }
    }
}

struct StudyRGB {
    let red: Double
    let green: Double
    let blue: Double

    init(_ hex: UInt32) {
        red = Double((hex >> 16) & 0xFF) / 255
        green = Double((hex >> 8) & 0xFF) / 255
        blue = Double(hex & 0xFF) / 255
    }

    var color: Color { Color(red: red, green: green, blue: blue) }
}

public struct StudyBadge: View {
    private let symbol: String
    private let tint: StudyTint
    private let size: Size

    static let foreground = StudyRGB(0x211637)

    public enum Size {
        case regular, large

        var side: CGFloat {
            switch self {
            case .regular: return 34
            case .large: return 62
            }
        }
    }

    public init(symbol: String, tint: StudyTint, size: Size = .regular) {
        self.symbol = symbol
        self.tint = tint
        self.size = size
    }

    public var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size.side * 0.44, weight: .semibold))
            .foregroundColor(Self.foreground.color)
            .frame(width: size.side, height: size.side)
            .background(RoundedRectangle(cornerRadius: size.side * 0.31).fill(tint.color))
            .accessibilityHidden(true)
    }
}

public extension StudyTheme {
    static var screenTitle: Font { .system(.title, design: .rounded).weight(.bold) }
    static var cardTitle: Font { .system(.title2, design: .rounded).weight(.semibold) }
}

public struct StudyCard<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    private let tint: StudyTint
    private let content: Content

    public init(tint: StudyTint, @ViewBuilder content: () -> Content) {
        self.tint = tint
        self.content = content()
    }

    public var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(StudyTheme.cardPadding)
            .background(
                RoundedRectangle(cornerRadius: StudyTheme.cornerRadius).fill(
                    LinearGradient(gradient: Gradient(colors: [tint.color.opacity(scheme == .dark ? 0.30 : 0.68), StudyTheme.panel(for: scheme)]),
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                )
            )
    }
}

public struct StudyPrimaryAction: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let progress: Double?

    public init(progress: Double? = nil) { self.progress = progress }

    public func makeBody(configuration: Configuration) -> some View {
        let amount = min(1, max(0, progress ?? 1))
        return configuration.label
            .font(.body.weight(.semibold))
            .foregroundColor(StudyTheme.ink)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .background(
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        StudyTheme.wine
                        LinearGradient(gradient: Gradient(colors: [StudyTheme.wine, StudyTheme.garnet]),
                                       startPoint: .leading, endPoint: .trailing)
                            .frame(width: proxy.size.width * amount)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                }
            )
            .opacity(enabled ? (configuration.isPressed ? 0.76 : 1) : 0.50)
            .animation(reduceMotion ? nil : .linear(duration: 0.6), value: amount)
            .contentShape(Rectangle())
    }
}

public struct StudyStepControl: View {
    private let title: String
    @Binding private var value: Int
    private let range: ClosedRange<Int>
    private let step: Int

    public init(_ title: String, value: Binding<Int>, in range: ClosedRange<Int>, step: Int = 1) {
        self.title = title
        _value = value
        self.range = range
        self.step = step
    }

    public var body: some View {
        HStack(spacing: 8) {
            Text(title).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            adjust("Уменьшить", icon: "minus", delta: -step, enabled: value > range.lowerBound)
            adjust("Увеличить", icon: "plus", delta: step, enabled: value < range.upperBound)
        }
    }

    private func adjust(_ label: String, icon: String, delta: Int, enabled: Bool) -> some View {
        Button {
            value = min(range.upperBound, max(range.lowerBound, value + delta))
        } label: {
            Image(systemName: icon)
                .frame(width: 44, height: 44)
                .background(Rectangle().strokeBorder(StudyTheme.muted.opacity(0.35), lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(StudyPressStyle())
        .disabled(!enabled)
        .accessibilityLabel(label + ": " + title)
    }
}

public extension StudyTheme {
    static var sectionTitle: Font { .system(.title, design: .default).weight(.bold) }
}

public extension View {
    func studySectionHeader(tint: StudyTint = .sky) -> some View {
        modifier(StudySectionHeader(tint: tint))
    }
}

private struct StudySectionHeader: ViewModifier {
    let tint: StudyTint

    func body(content: Content) -> some View {
        content
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                ZStack(alignment: .leading) {
                    Rectangle().fill(Color.primary.opacity(0.13)).frame(height: 1)
                    Rectangle().fill(tint.color).frame(width: 38, height: 2)
                },
                alignment: .bottom
            )
    }
}

public struct StudyPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled

    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(enabled ? (configuration.isPressed ? 0.76 : 1) : 0.55)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .animation(reduceMotion ? nil : StudyMotion.interaction, value: configuration.isPressed)
    }
}

public struct StudyEmptyState: View {
    private let title: String
    private let message: String
    private let symbol: String
    private let tint: StudyTint

    public init(_ title: String, message: String, symbol: String, tint: StudyTint = .violet) {
        self.title = title
        self.message = message
        self.symbol = symbol
        self.tint = tint
    }

    public var body: some View {
        VStack(spacing: StudyTheme.rowSpacing) {
            StudyBadge(symbol: symbol, tint: tint, size: .large)
            Text(title).font(StudyTheme.sectionTitle).accessibilityAddTraits(.isHeader)
            Text(message).font(.subheadline).foregroundColor(.secondary)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(StudyTheme.cardPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

public struct StudyProgressBar: View {
    private let value: Double
    private let total: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(value: Double, total: Double) {
        self.value = value
        self.total = total
    }

    public var body: some View {
        ProgressView(value: value, total: total)
            .animation(reduceMotion ? nil : StudyMotion.interaction, value: value)
    }
}


public struct StudyActionGroup<Content: View>: View {
    @Environment(\.sizeCategory) private var sizeCategory
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var widthClass
    #endif
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        if sizeCategory.isAccessibilityCategory {
            VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) { content }
        } else {
            #if os(iOS)
            if widthClass == .compact {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 124), alignment: .leading)],
                          alignment: .leading, spacing: StudyTheme.rowSpacing) { content }
            } else {
                HStack(spacing: StudyTheme.rowSpacing) { content }
            }
            #else
            HStack(spacing: StudyTheme.rowSpacing) { content }
            #endif
        }
    }
}


public extension View {
    func studyChrome() -> some View {
        self
            .foregroundColor(StudyTheme.ink)
            .accentColor(StudyTheme.accent(for: .dark))
            .buttonStyle(StudyPressStyle())
            #if os(macOS)
            .menuStyle(BorderlessButtonMenuStyle())
            #endif
            .background(StudyTheme.canvas(for: .dark).edgesIgnoringSafeArea(.all))
            .preferredColorScheme(.dark)
    }
}
