import AppKit
import Core
import DesignSystem
import SwiftUI

/// The About window: icon, name, version and a one-line description. Nothing else (Plan 007, Q3–Q5).
struct AboutView: View {
    @Environment(\.locale) private var locale
    private let version = AppVersion.marketing(from: Bundle.main.infoDictionary)

    var body: some View {
        VStack(spacing: Spacing.m) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: Layout.About.iconSize, height: Layout.About.iconSize)
                .accessibilityHidden(true)

            VStack(spacing: Spacing.xs) {
                // The app name is never translated.
                Text(verbatim: "DeskMate")
                    .font(Typography.title)
                if let version {
                    Text("Version \(version)")
                        .font(Typography.secondary)
                        .foregroundStyle(Palette.textSecondary)
                }
            }

            Text("A calm place for your daily tasks and notes.")
                .font(Typography.body)
                .foregroundStyle(Palette.textSecondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, Spacing.xl)
        .padding(.bottom, Spacing.xl)
        .frame(width: Layout.About.width)
        // Not shown (hidden title bar), but used by the Window menu and Mission Control.
        // AppKit reads scene titles from the bundle, so the selected language is passed in (D-016).
        .navigationTitle(Self.title(in: locale))
    }

    static func title(in locale: Locale) -> String {
        var resource = LocalizedStringResource("About DeskMate")
        resource.locale = locale
        return String(localized: resource)
    }
}
