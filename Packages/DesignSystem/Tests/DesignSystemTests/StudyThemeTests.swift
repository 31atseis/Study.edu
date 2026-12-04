import Foundation
import Testing
@testable import DesignSystem

@Test func everyBadgeSymbolHasAccessibleContrast() {
    let foreground = luminance(of: StudyBadge.foreground)

    for tint in StudyTint.allCases {
        let background = luminance(of: tint.rgb)
        let contrast = (max(foreground, background) + 0.05) / (min(foreground, background) + 0.05)
        #expect(contrast >= 4.5, "Insufficient badge contrast for \(tint)")
    }
}

private func luminance(of color: StudyRGB) -> Double {
    0.2126 * linear(color.red) + 0.7152 * linear(color.green) + 0.0722 * linear(color.blue)
}

private func linear(_ component: Double) -> Double {
    if component <= 0.04045 {
        return component / 12.92
    }
    return pow((component + 0.055) / 1.055, 2.4)
}
