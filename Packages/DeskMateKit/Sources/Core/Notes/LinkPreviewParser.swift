import Foundation

/// What a web page says about itself for a preview card (plan 016): its title and picture, from
/// the Open Graph and Twitter tags or else the `<title>`. Pure, so it is tested without a network.
public enum LinkPreviewParser {
    public struct Result: Equatable, Sendable {
        public let title: String?
        public let imageURL: URL?
    }

    /// Reads the page's head. Relative picture addresses are taken against `baseURL`; only
    /// `http` and `https` pictures count.
    public static func parse(html: String, baseURL: URL) -> Result {
        let head = html.range(of: "</head>", options: .caseInsensitive).map { String(html[..<$0.lowerBound]) } ?? html
        var metas: [String: String] = [:]
        for match in head.matches(of: /<meta\s[^>]*>/.ignoresCase()) {
            let tag = String(match.0)
            guard let key = attribute("property", in: tag) ?? attribute("name", in: tag),
                  let content = attribute("content", in: tag) else { continue }
            let lowered = key.lowercased()
            if metas[lowered] == nil { metas[lowered] = decode(content) }
        }
        var title = metas["og:title"] ?? metas["twitter:title"]
        if title == nil, let match = head.firstMatch(of: /<title[^>]*>([^<]*)<\/title>/.ignoresCase()) {
            title = decode(String(match.1))
        }
        title = title?.trimmingCharacters(in: .whitespacesAndNewlines)
        if title?.isEmpty == true { title = nil }
        let image = (metas["og:image:secure_url"] ?? metas["og:image"] ?? metas["twitter:image"])
            .flatMap { URL(string: $0.trimmingCharacters(in: .whitespaces), relativeTo: baseURL)?.absoluteURL }
            .flatMap { ["http", "https"].contains($0.scheme?.lowercased() ?? "") ? $0 : nil }
        return Result(title: title, imageURL: image)
    }

    private static func attribute(_ name: String, in tag: String) -> String? {
        let pattern = "\\b\(name)\\s*=\\s*(\"([^\"]*)\"|'([^']*)')"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = regex.firstMatch(in: tag, range: NSRange(tag.startIndex..., in: tag))
        else { return nil }
        for group in [2, 3] {
            if let range = Range(match.range(at: group), in: tag) { return String(tag[range]) }
        }
        return nil
    }

    /// The few HTML entities titles use.
    private static func decode(_ text: String) -> String {
        var result = text
        for (entity, character) in [("&amp;", "&"), ("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'"), ("&lt;", "<"), ("&gt;", ">"), ("&nbsp;", " ")] {
            result = result.replacingOccurrences(of: entity, with: character)
        }
        return result
    }
}
