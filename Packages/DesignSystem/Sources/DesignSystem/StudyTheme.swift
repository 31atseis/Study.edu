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
    static func sectionGradient(for scheme: ColorScheme, tint: StudyTint) -> LinearGradient {
        let colors = scheme == .dark
            ? [tint.color.opacity(0.25), StudyTint.violet.color.opacity(0.14), panel(for: scheme)]
            : [tint.color.opacity(0.58), StudyTint.violet.color.opacity(0.28), StudyTint.coral.color.opacity(0.24)]
        return LinearGradient(gradient: Gradient(colors: colors), startPoint: .topTrailing, endPoint: .bottomLeading)
    }

    static var sectionTitle: Font { .system(.title2, design: .default).weight(.black) }
}

public extension View {
    func studySectionHeader(tint: StudyTint = .sky) -> some View {
        modifier(StudySectionHeader(tint: tint))
    }
}

private struct StudySectionHeader: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    let tint: StudyTint

    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: StudyTheme.cornerRadius)
                    .fill(StudyTheme.panel(for: scheme))
                    .overlay(RoundedRectangle(cornerRadius: StudyTheme.cornerRadius)
                        .fill(StudyTheme.sectionGradient(for: scheme, tint: tint)))
            )
    }
}
