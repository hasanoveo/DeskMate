import CoreGraphics
import AppKit
import SwiftUI
import Testing
@testable import DesignSystem

@Suite struct TokenTests {
    @Test func spacingMatchesDesignScale() {
        // DESIGN.md §9: 4 / 8 / 12 / 16 / 24 / 32.
        #expect(Spacing.scale == [4, 8, 12, 16, 24, 32])
    }

    @Test func spacingIsOnFourPointGrid() {
        for value in Spacing.scale {
            #expect(value.truncatingRemainder(dividingBy: 4) == 0, "\(value) is off the 4 pt grid")
        }
    }

    @Test func scalesAreStrictlyIncreasing() {
        func isIncreasing<T: Comparable>(_ values: [T]) -> Bool {
            zip(values, values.dropFirst()).allSatisfy { $0 < $1 }
        }
        #expect(isIncreasing(Spacing.scale))
        #expect(isIncreasing(Radius.scale))
        #expect(isIncreasing(Motion.scale))
    }

    @Test func radiiAreOnFourPointGrid() {
        for value in Radius.scale {
            #expect(value > 0)
            #expect(value.truncatingRemainder(dividingBy: 4) == 0)
        }
    }

    @Test func animationsAreShort() {
        for duration in Motion.scale {
            #expect(duration > 0)
            #expect(duration <= Motion.maximum)
        }
    }

    @Test func aboutWindowSizesAreOnFourPointGrid() {
        for value in [Layout.About.width, Layout.About.iconSize] {
            #expect(value > 0)
            #expect(value.truncatingRemainder(dividingBy: 4) == 0, "\(value) is off the 4 pt grid")
        }
        // The icon leaves room for the side margins.
        #expect(Layout.About.iconSize + 2 * Spacing.xl < Layout.About.width)
    }

    @Test func reduceMotionDisablesAnimation() {
        #expect(Motion.animation(Motion.fast, reduceMotion: true) == nil)
        #expect(Motion.animation(Motion.fast, reduceMotion: false) != nil)
    }

    @MainActor
    @Test func editorFontsFollowTheSystemTextStyles() {
        // Sizes come from the system text styles, so they follow the Mac's text size setting.
        let body = NSFont.preferredFont(forTextStyle: .body).pointSize
        #expect(Typography.Editor.body.pointSize == body)
        #expect(Typography.Editor.code.pointSize == body)
        #expect(Typography.Editor.code.isFixedPitch)
        #expect(Typography.Editor.heading(1).pointSize == NSFont.preferredFont(forTextStyle: .title2).pointSize)
        #expect(Typography.Editor.heading(2).pointSize == NSFont.preferredFont(forTextStyle: .title3).pointSize)
        #expect(Typography.Editor.heading(3).pointSize == NSFont.preferredFont(forTextStyle: .headline).pointSize)
        // Deeper levels look like level 3; headings step down and never go below the text.
        #expect(Typography.Editor.heading(6) == Typography.Editor.heading(3))
        #expect(Typography.Editor.heading(1).pointSize > Typography.Editor.heading(2).pointSize)
        #expect(Typography.Editor.heading(2).pointSize > Typography.Editor.heading(3).pointSize)
        #expect(Typography.Editor.heading(3).pointSize >= body)
    }

    /// Plan 018: the text size of Settings scales the editors' fonts, in whole points and in step.
    @MainActor
    @Test func editorFontsScaleWithTheTextSizeSetting() {
        let body = NSFont.preferredFont(forTextStyle: .body).pointSize
        let scale: CGFloat = 15.0 / 13
        #expect(Typography.Editor.body(scale: scale).pointSize == (body * scale).rounded())
        #expect(Typography.Editor.code(scale: scale).pointSize == (body * scale).rounded())
        #expect(Typography.Editor.code(scale: scale).isFixedPitch)
        #expect(Typography.Editor.heading(1, scale: scale).pointSize > Typography.Editor.heading(1, scale: 1).pointSize)
        #expect(Typography.Editor.heading(1, scale: scale).pointSize > Typography.Editor.heading(2, scale: scale).pointSize)
        // Without the setting nothing changes: the system's own fonts.
        #expect(Typography.Editor.body(scale: 1) == NSFont.preferredFont(forTextStyle: .body))
    }

    @Test func rowHoverIsASystemFill() {
        // A system color, so light and dark mode follow macOS (plan 012, T10).
        #expect(Palette.rowHover == Color(nsColor: .quaternarySystemFill))
    }

    @Test func editorPreviewSizesAreSmallAndPositive() {
        let sizes = [Layout.Editor.quoteIndent, Layout.Editor.quoteBarWidth, Layout.Editor.quoteBarInset, Layout.Editor.ruleWidth]
        #expect(sizes.allSatisfy { $0 > 0 })
        #expect(Layout.Editor.quoteBarInset + Layout.Editor.quoteBarWidth < Layout.Editor.quoteIndent, "the bar stays clear of the text")
        #expect(Layout.Editor.checkboxScale > 0.5 && Layout.Editor.checkboxScale <= 1)
    }
}
