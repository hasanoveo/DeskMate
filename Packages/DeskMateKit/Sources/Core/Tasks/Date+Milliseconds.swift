import Foundation

public extension Date {
    /// Whole milliseconds since 1970. Tasks store their timestamps this way so a
    /// task read back from the database is exactly equal to the one written.
    var millisecondsSince1970: Int64 {
        Int64((timeIntervalSince1970 * 1000).rounded())
    }

    init(millisecondsSince1970 milliseconds: Int64) {
        self.init(timeIntervalSince1970: Double(milliseconds) / 1000)
    }

    /// This date at millisecond precision.
    var roundedToMilliseconds: Date {
        Date(millisecondsSince1970: millisecondsSince1970)
    }
}
