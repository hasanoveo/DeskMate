import CoreGraphics

/// Spacing scale on a 4 pt grid (DESIGN.md §9). Screens use these values only.
public enum Spacing {
    public static let xs: CGFloat = 4
    public static let s: CGFloat = 8
    public static let m: CGFloat = 12
    public static let l: CGFloat = 16
    public static let xl: CGFloat = 24
    public static let xxl: CGFloat = 32

    /// The whole scale, smallest first.
    public static let scale: [CGFloat] = [xs, s, m, l, xl, xxl]
}
