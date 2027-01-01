import CoreGraphics
import Foundation

/// The logo mark as shapes, read from the brand's SVG file (`Brand/logo-mark.svg`), so the
/// file stays the one source of the mark and of the brand color (D-038). The reader knows
/// only what that file is made of: circles, rectangles with rounded corners and one fill
/// color. In a PDF the mark is drawn as paths, so it stays sharp at any zoom.
public struct LogoMark: Sendable {
    enum Shape: Hashable, Sendable {
        case circle(center: CGPoint, radius: CGFloat)
        case rect(CGRect, cornerRadius: CGFloat)
    }

    /// The size of the drawing in the file's own units.
    public let size: CGSize
    let shapes: [Shape]
    /// The mark's color in the file — red, green, blue in 0…1 — or `nil` when the file
    /// takes the color of the text around it.
    public let color: [CGFloat]?

    /// `nil` when `svg` has no size or no shape this reader knows.
    public init?(svg: Data) {
        let reader = Reader()
        let parser = XMLParser(data: svg)
        parser.delegate = reader
        guard parser.parse(), let size = reader.size, size.width > 0, size.height > 0, !reader.shapes.isEmpty else {
            return nil
        }
        self.size = size
        shapes = reader.shapes
        color = reader.color
    }

    /// Height of the mark when it is `width` wide: the proportions never change.
    public func height(forWidth width: CGFloat) -> CGFloat {
        width * size.height / size.width
    }

    /// Fills the mark into `rect` (its proportions are the caller's to keep) in a context
    /// whose origin is at the bottom left, like a PDF page. The fill color is the context's.
    func fill(in rect: CGRect, context: CGContext) {
        let scaleX = rect.width / size.width
        let scaleY = rect.height / size.height
        // The file counts y downwards from the top.
        func placed(_ box: CGRect) -> CGRect {
            CGRect(
                x: rect.minX + box.minX * scaleX,
                y: rect.maxY - box.maxY * scaleY,
                width: box.width * scaleX,
                height: box.height * scaleY
            )
        }
        for shape in shapes {
            switch shape {
            case let .circle(center, radius):
                context.fillEllipse(in: placed(CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)))
            case let .rect(box, cornerRadius):
                let target = placed(box)
                let radius = min(cornerRadius * scaleX, target.width / 2, target.height / 2)
                context.addPath(CGPath(roundedRect: target, cornerWidth: radius, cornerHeight: radius, transform: nil))
                context.fillPath()
            }
        }
    }

    private final class Reader: NSObject, XMLParserDelegate {
        var size: CGSize?
        var shapes: [Shape] = []
        var color: [CGFloat]?
        private var styleText: String?

        func parser(
            _ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
            attributes: [String: String]
        ) {
            func number(_ key: String) -> CGFloat? { attributes[key].flatMap(Double.init).map { CGFloat($0) } }
            switch name {
            case "svg":
                if let box = attributes["viewBox"]?.split(whereSeparator: { $0 == " " || $0 == "," }).compactMap({ Double($0) }),
                   box.count == 4 {
                    size = CGSize(width: box[2], height: box[3])
                } else if let width = number("width"), let height = number("height") {
                    size = CGSize(width: width, height: height)
                }
                if let fill = attributes["fill"] { color = Self.rgb(fill) ?? color }
            case "circle":
                if let x = number("cx"), let y = number("cy"), let radius = number("r") {
                    shapes.append(.circle(center: CGPoint(x: x, y: y), radius: radius))
                }
            case "rect":
                if let width = number("width"), let height = number("height") {
                    let box = CGRect(x: number("x") ?? 0, y: number("y") ?? 0, width: width, height: height)
                    shapes.append(.rect(box, cornerRadius: number("rx") ?? 0))
                }
            case "style":
                styleText = ""
            default:
                break
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            styleText? += string
        }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            guard name == "style", let text = styleText else { return }
            styleText = nil
            // The first fill is the mark's own color; later ones are for dark backgrounds.
            if color == nil, let match = text.firstMatch(of: /fill:\s*(#[0-9A-Fa-f]{6})/) {
                color = Self.rgb(String(match.1))
            }
        }

        /// "#4B3FD6" → its red, green and blue; `nil` for anything else ("currentColor").
        private static func rgb(_ text: String) -> [CGFloat]? {
            guard text.hasPrefix("#"), text.count == 7, let value = UInt32(text.dropFirst(), radix: 16) else { return nil }
            return [16, 8, 0].map { CGFloat((value >> $0) & 0xFF) / 255 }
        }
    }
}
