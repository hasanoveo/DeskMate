import Foundation

/// Turns a title into a name a file can have (plan 006): the PDF of a task, the files of
/// an export.
public enum FileName {
    /// The longest name made from a title, in characters; the extension comes on top.
    public static let maxLength = 80

    /// `text` without what a file name cannot hold — path separators, the characters other
    /// systems refuse, line breaks — with runs of spaces collapsed, no dots or spaces at
    /// the ends (a leading dot would hide the file) and cut to `maxLength`. `nil` when
    /// nothing is left.
    public static func cleaned(_ text: String, maxLength: Int = FileName.maxLength) -> String? {
        let forbidden: Set<Character> = ["/", "\\", ":", "*", "?", "\"", "<", ">", "|"]
        let replaced = String(text.map { character in
            forbidden.contains(character) || character.isNewline
                || character.unicodeScalars.contains(where: { $0.properties.generalCategory == .control })
                ? " " : character
        })
        let collapsed = replaced.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let trimmed = trimEnds(String(trimEnds(collapsed).prefix(maxLength)))
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func trimEnds(_ text: String) -> String {
        text.trimmingCharacters(in: CharacterSet(charactersIn: ". ").union(.whitespaces))
    }
}
