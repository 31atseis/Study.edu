import SwiftUI

public enum StudyTheme {
    public static let rowSpacing: CGFloat = 12
    public static let cardPadding: CGFloat = 24
    public static let cornerRadius: CGFloat = 22

    public static func accent(for scheme: ColorScheme) -> Color {
        (scheme == .dark ? StudyRGB(0xC4B5FF) : StudyRGB(0x5233B8)).color
    }

    public static func canvas(for scheme: ColorScheme) -> Color {
        (scheme == .dark ? StudyRGB(0x181725) : StudyRGB(0xF5F2FB)).color
    }

    public static func panel(for scheme: ColorScheme) -> Color {
        (scheme == .dark ? StudyRGB(0x242235) : StudyRGB(0xFFFFFF)).color
    }
}

public enum StudyTint: CaseIterable {
    case coral, amber, lime, teal, sky, indigo, violet, rose

    public var color: Color { rgb.color }

    var rgb: StudyRGB {
        switch self {
        case .coral: return StudyRGB(0xFFAA95)
        case .amber: return StudyRGB(0xF9CC75)
        case .lime: return StudyRGB(0xD5ED86)
        case .teal: return StudyRGB(0x87E5CC)
        case .sky: return StudyRGB(0xA7DAFB)
        case .indigo: return StudyRGB(0xB9BBFF)
        case .violet: return StudyRGB(0xDBBAFD)
        case .rose: return StudyRGB(0xF8B6D7)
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
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundColor(StudyBadge.foreground.color)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .background(RoundedRectangle(cornerRadius: 14).fill(StudyTint.indigo.color))
            .opacity(enabled ? (configuration.isPressed ? 0.75 : 1) : 0.5)
            .contentShape(Rectangle())
    }
}

public extension StudyTheme {
    static var sectionTitle: Font { .system(.title, design: .serif).weight(.semibold) }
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
