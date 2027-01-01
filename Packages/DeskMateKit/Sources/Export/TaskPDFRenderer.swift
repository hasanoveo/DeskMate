import AppKit
import Core
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Draws a task's document as a PDF (plan 006, T3): real text that can be selected and
/// searched, flowing over as many pages as it needs. The page is always white with dark
/// text — it does not follow the Mac's appearance. All measures come from `PDFStyle`.
///
/// The page, top to bottom: a strip with the logo mark and the day the document was made
/// (first page only) → the title → the properties in two columns → a thin rule → the
/// notes → the checklist → the linked notes; a page number only when there are several.
/// An image alone on its line is drawn in place and links can be clicked (plan 018).
public struct TaskPDFRenderer: Sendable {
    /// The paper, in points; the app passes the system's default paper size (T4).
    public var pageSize: CGSize
    /// The logo mark for the top strip; without it the strip only has the date.
    public var logo: LogoMark?
    /// The program named in the file as its maker.
    public var creator: String?
    public var style: PDFStyle

    public init(pageSize: CGSize, logo: LogoMark? = nil, creator: String? = nil, style: PDFStyle = PDFStyle()) {
        self.pageSize = pageSize
        self.logo = logo
        self.creator = creator
        self.style = style
    }

    /// - Parameter assets: The images the document's text shows and what is stored about its web
    ///   addresses; what is missing is written as text. Nothing is fetched here.
    public func render(_ document: TaskDocument, assets: DocumentAssets = DocumentAssets()) -> Data {
        let content = CGRect(origin: .zero, size: pageSize).insetBy(dx: style.margin, dy: style.margin).size
        let text = Composer(style: style, assets: assets, contentSize: content).compose(document)
        let framesetter = CTFramesetterCreateWithAttributedString(text)

        // Lay out first: the page count is part of what is drawn.
        var pages: [(frame: CTFrame, rect: CGRect)] = []
        var location = 0
        while location < text.length {
            guard let page = layOutPage(pages.count, from: location, of: text, with: framesetter) else { break }
            pages.append((page.frame, page.rect))
            location += page.length
        }

        let data = NSMutableData()
        var mediaBox = CGRect(origin: .zero, size: pageSize)
        var info: [CFString: Any] = [kCGPDFContextTitle: document.title]
        if let creator { info[kCGPDFContextCreator] = creator }
        guard let consumer = CGDataConsumer(data: data),
              let context = CGContext(consumer: consumer, mediaBox: &mediaBox, info as CFDictionary)
        else { return Data() }

        for (index, page) in pages.enumerated() {
            context.beginPDFPage(nil)
            if index == 0 { drawTopStrip(date: document.createdOn, in: context) }
            context.textMatrix = .identity
            CTFrameDraw(page.frame, context)
            drawRulesAndQuoteBars(of: page.frame, in: page.rect, text: text, context: context)
            drawImagesAndLinks(of: page.frame, in: page.rect, text: text, context: context)
            if pages.count > 1 {
                drawRightAligned("\(index + 1) / \(pages.count)", baseline: style.footerBaseline, in: context)
            }
            context.endPDFPage()
        }
        context.closePDF()
        return data as Data
    }

    // MARK: - Pages

    /// Height of the strip at the top of the first page.
    private var topStripHeight: CGFloat {
        if let logo { return logo.height(forWidth: style.logoWidth) }
        let font = Fonts.regular(style.smallSize)
        return CTFontGetAscent(font) + CTFontGetDescent(font)
    }

    private func bodyRect(page: Int) -> CGRect {
        var rect = CGRect(origin: .zero, size: pageSize).insetBy(dx: style.margin, dy: style.margin)
        if page == 0 { rect.size.height -= topStripHeight + style.headerGap }
        return rect
    }

    /// The frame of one page and how much text it holds; `nil` when nothing fits.
    private func layOutPage(
        _ index: Int, from location: Int, of text: NSAttributedString, with framesetter: CTFramesetter
    ) -> (frame: CTFrame, rect: CGRect, length: Int)? {
        var rect = bodyRect(page: index)
        guard rect.width > 0, rect.height > 0 else { return nil }
        var frame = CTFramesetterCreateFrame(framesetter, CFRange(location: location, length: 0), CGPath(rect: rect, transform: nil), nil)
        // A heading is not left alone at the bottom of a page: it moves on with its text.
        for _ in 0..<3 {
            let visible = CTFrameGetVisibleStringRange(frame)
            guard location + visible.length < text.length,
                  let lines = CTFrameGetLines(frame) as? [CTLine], lines.count > 1, let last = lines.last,
                  text.attribute(Key.keepWithNext, at: CTLineGetStringRange(last).location, effectiveRange: nil) != nil
            else { break }
            var origins = [CGPoint](repeating: .zero, count: lines.count)
            CTFrameGetLineOrigins(frame, CFRange(location: 0, length: 0), &origins)
            var ascent: CGFloat = 0
            _ = CTLineGetTypographicBounds(last, &ascent, nil, nil)
            let cut = origins[lines.count - 1].y + ascent + 1
            rect = CGRect(x: rect.minX, y: rect.minY + cut, width: rect.width, height: rect.height - cut)
            frame = CTFramesetterCreateFrame(framesetter, CFRange(location: location, length: 0), CGPath(rect: rect, transform: nil), nil)
        }
        let length = CTFrameGetVisibleStringRange(frame).length
        return length > 0 ? (frame, rect, length) : nil
    }

    // MARK: - Drawing

    private func drawTopStrip(date: String, in context: CGContext) {
        let top = pageSize.height - style.margin
        let height = topStripHeight
        if let logo {
            let color = logo.color ?? [style.textGray, style.textGray, style.textGray]
            context.setFillColor(CGColor(srgbRed: color[0], green: color[1], blue: color[2], alpha: 1))
            logo.fill(in: CGRect(x: style.margin, y: top - height, width: style.logoWidth, height: height), context: context)
        }
        // The date sits on the strip's middle line.
        let font = Fonts.regular(style.smallSize)
        drawRightAligned(date, baseline: top - height / 2 - CTFontGetCapHeight(font) / 2, in: context)
    }

    private func drawRightAligned(_ string: String, baseline: CGFloat, in context: CGContext) {
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: [
            Key.font: Fonts.regular(style.smallSize),
            Key.color: CGColor(gray: style.secondaryGray, alpha: 1),
        ]))
        let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        context.textMatrix = .identity
        context.textPosition = CGPoint(x: pageSize.width - style.margin - width, y: baseline)
        CTLineDraw(line, context)
    }

    /// What text alone cannot draw: the thin rules and the bar beside a quote.
    private func drawRulesAndQuoteBars(of frame: CTFrame, in rect: CGRect, text: NSAttributedString, context: CGContext) {
        guard let lines = CTFrameGetLines(frame) as? [CTLine], !lines.isEmpty else { return }
        var origins = [CGPoint](repeating: .zero, count: lines.count)
        CTFrameGetLineOrigins(frame, CFRange(location: 0, length: 0), &origins)
        context.setFillColor(CGColor(gray: style.ruleGray, alpha: 1))
        for (line, origin) in zip(lines, origins) {
            let range = CTLineGetStringRange(line)
            guard range.length > 0 else { continue }
            let attributes = text.attributes(at: range.location, effectiveRange: nil)
            let baseline = rect.minY + origin.y
            drawStrikethrough(in: line, origin: CGPoint(x: rect.minX + origin.x, y: baseline), text: text, context: context)
            if attributes[Key.rule] != nil {
                context.fill(CGRect(x: rect.minX, y: baseline, width: rect.width, height: style.ruleWidth))
            } else if attributes[Key.quote] != nil {
                var ascent: CGFloat = 0
                var descent: CGFloat = 0
                _ = CTLineGetTypographicBounds(line, &ascent, &descent, nil)
                // Bars of neighbouring lines meet, so a quote of several lines has one bar.
                context.fill(CGRect(
                    x: rect.minX,
                    y: baseline - descent - style.lineSpacing,
                    width: style.quoteBarWidth,
                    height: ascent + descent + style.lineSpacing
                ))
            }
        }
    }
}

extension TaskPDFRenderer {
    /// Images are drawn where their place was kept in the text, and every run of a link gets an
    /// area that opens its address (plan 018).
    fileprivate func drawImagesAndLinks(of frame: CTFrame, in rect: CGRect, text: NSAttributedString, context: CGContext) {
        guard let lines = CTFrameGetLines(frame) as? [CTLine], !lines.isEmpty else { return }
        var origins = [CGPoint](repeating: .zero, count: lines.count)
        CTFrameGetLineOrigins(frame, CFRange(location: 0, length: 0), &origins)
        for (line, origin) in zip(lines, origins) {
            guard let runs = CTLineGetGlyphRuns(line) as? [CTRun] else { continue }
            for run in runs {
                let range = CTRunGetStringRange(run)
                guard range.length > 0 else { continue }
                let attributes = text.attributes(at: range.location, effectiveRange: nil)
                let image = attributes[Key.image] as? PlacedImage
                let link = (attributes[Key.link] as? String).flatMap(URL.init(string:))
                guard image != nil || link != nil else { continue }
                var ascent: CGFloat = 0
                var descent: CGFloat = 0
                let width = CGFloat(CTRunGetTypographicBounds(run, CFRange(location: 0, length: 0), &ascent, &descent, nil))
                let x = rect.minX + origin.x + CTLineGetOffsetForStringIndex(line, range.location, nil)
                let baseline = rect.minY + origin.y
                if let image {
                    let area = CGRect(x: x, y: baseline, width: image.size.width, height: image.size.height)
                    context.interpolationQuality = .high
                    context.draw(image.image, in: area)
                    if let link { context.setURL(link as CFURL, for: area) }
                } else if let link {
                    context.setURL(link as CFURL, for: CGRect(x: x, y: baseline - descent, width: width, height: ascent + descent))
                }
            }
        }
    }

    /// A line through the struck runs of `line`, at half the x-height, in the text's color.
    fileprivate func drawStrikethrough(in line: CTLine, origin: CGPoint, text: NSAttributedString, context: CGContext) {
        guard let runs = CTLineGetGlyphRuns(line) as? [CTRun] else { return }
        for run in runs {
            let range = CTRunGetStringRange(run)
            guard range.length > 0, text.attribute(Key.struck, at: range.location, effectiveRange: nil) != nil else { continue }
            let attributes = text.attributes(at: range.location, effectiveRange: nil)
            let font = attributes[Key.font].map { $0 as! CTFont } ?? Fonts.regular(12)
            let start = CTLineGetOffsetForStringIndex(line, range.location, nil)
            let width = CGFloat(CTRunGetTypographicBounds(run, CFRange(location: 0, length: 0), nil, nil, nil))
            let thickness = max(CTFontGetUnderlineThickness(font), 0.5)
            context.saveGState()
            if let color = attributes[Key.color] { context.setFillColor(color as! CGColor) }
            context.fill(CGRect(x: origin.x + start, y: origin.y + CTFontGetXHeight(font) / 2, width: width, height: thickness))
            context.restoreGState()
        }
    }
}

// MARK: - Text

private enum Key {
    static let font = NSAttributedString.Key(kCTFontAttributeName as String)
    static let color = NSAttributedString.Key(kCTForegroundColorAttributeName as String)
    static let paragraph = NSAttributedString.Key(kCTParagraphStyleAttributeName as String)
    /// A line that is drawn as a thin rule.
    static let rule = NSAttributedString.Key("deskmate.rule")
    /// Text with a line through it (Core Text does not draw strikethrough itself).
    static let struck = NSAttributedString.Key("deskmate.struck")
    /// A line of a quote: a bar is drawn beside it.
    static let quote = NSAttributedString.Key("deskmate.quote")
    /// A heading: it stays on the same page as what follows it.
    static let keepWithNext = NSAttributedString.Key("deskmate.keepWithNext")
    /// The place of an image (plan 018): the value is a `PlacedImage`.
    static let image = NSAttributedString.Key("deskmate.image")
    /// The address a run opens when it is clicked (plan 018).
    static let link = NSAttributedString.Key("deskmate.link")
    static let runDelegate = NSAttributedString.Key(kCTRunDelegateAttributeName as String)
}

/// An image ready for the page: its pixels, made smaller when there were more than the page
/// can show, and the size it is drawn at, in points.
final class PlacedImage {
    let image: CGImage
    let size: CGSize

    init(image: CGImage, size: CGSize) {
        self.image = image
        self.size = size
    }

    /// Reads `data` as an image that fits `width` and `maxHeight`: never drawn larger than it is
    /// (as in the editor, D-142), and kept with at most `maxPixels` on its longest side. A photo
    /// goes into the file as JPEG, anything else as it is — a screenshot keeps its sharp text.
    static func make(from data: Data, width: CGFloat, maxHeight: CGFloat, maxPixels: Int, quality: CGFloat) -> PlacedImage? {
        guard width > 0, maxHeight > 0,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let pixelWidth = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let pixelHeight = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              pixelWidth > 0, pixelHeight > 0,
              let scaled = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: min(maxPixels, max(pixelWidth, pixelHeight)),
              ] as CFDictionary)
        else { return nil }
        // The size in points, as the editor shows it: a Retina screenshot is half its pixels.
        var natural = NSImage(data: data)?.size ?? .zero
        if natural.width <= 0 || natural.height <= 0 { natural = CGSize(width: scaled.width, height: scaled.height) }
        let scale = min(1, width / natural.width, maxHeight / natural.height)
        let size = CGSize(width: (natural.width * scale).rounded(), height: (natural.height * scale).rounded())
        guard size.width >= 1, size.height >= 1 else { return nil }
        return PlacedImage(image: photo(scaled, of: source, quality: quality) ?? scaled, size: size)
    }

    /// `image` as JPEG when its source is a photo format; a PDF keeps such an image as it is given.
    private static func photo(_ image: CGImage, of source: CGImageSource, quality: CGFloat) -> CGImage? {
        guard let identifier = CGImageSourceGetType(source) as String?, let type = UTType(identifier),
              type.conforms(to: .jpeg) || type.conforms(to: .heic) || type.conforms(to: .heif)
        else { return nil }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(destination), let provider = CGDataProvider(data: output) else { return nil }
        return CGImage(jpegDataProviderSource: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// Keeps the image's place in a line of text: as tall and as wide as the image, on the baseline.
    var runDelegate: CTRunDelegate? {
        var callbacks = CTRunDelegateCallbacks(
            version: kCTRunDelegateVersion1,
            dealloc: { Unmanaged<PlacedImage>.fromOpaque($0).release() },
            getAscent: { Unmanaged<PlacedImage>.fromOpaque($0).takeUnretainedValue().size.height },
            getDescent: { _ in 0 },
            getWidth: { Unmanaged<PlacedImage>.fromOpaque($0).takeUnretainedValue().size.width }
        )
        return CTRunDelegateCreate(&callbacks, Unmanaged.passRetained(self).toOpaque())
    }
}

private enum Fonts {
    static func regular(_ size: CGFloat) -> CTFont {
        NSFont.systemFont(ofSize: size)
    }

    static func semibold(_ size: CGFloat) -> CTFont {
        NSFont.systemFont(ofSize: size, weight: .semibold)
    }

    static func make(size: CGFloat, bold: Bool = false, italic: Bool = false, code: Bool = false) -> CTFont {
        let base: CTFont = code
            ? NSFont.monospacedSystemFont(ofSize: size, weight: bold ? .semibold : .regular)
            : NSFont.systemFont(ofSize: size, weight: bold ? .semibold : .regular)
        guard italic else { return base }
        return CTFontCreateCopyWithSymbolicTraits(base, 0, nil, .traitItalic, .traitItalic) ?? base
    }
}

/// Builds the one attributed text that the pages are cut from.
private final class Composer {
    private struct Piece {
        var text: String
        var font: CTFont
        var gray: CGFloat
        /// Between "~~" marks: a line is drawn through it (plan 013).
        var isStruck = false
        /// The address the piece opens when it is clicked (plan 018).
        var link: String?
        /// An image drawn in place of the piece's text (plan 018).
        var image: PlacedImage?
    }

    private let style: PDFStyle
    private let assets: DocumentAssets
    /// The page without its margins: the widest and (by a share) the tallest an image gets.
    private let contentSize: CGSize
    private let text = NSMutableAttributedString()
    /// How many images have been placed so far.
    private var imageCount = 0

    init(style: PDFStyle, assets: DocumentAssets, contentSize: CGSize) {
        self.style = style
        self.assets = assets
        self.contentSize = contentSize
    }

    func compose(_ document: TaskDocument) -> NSAttributedString {
        paragraph([Piece(text: document.title, font: Fonts.semibold(style.titleSize), gray: style.textGray)], before: 0)

        if !document.properties.isEmpty {
            let labelFont = Fonts.regular(style.bodySize)
            let column = (document.properties.map { width(of: $0.label, font: labelFont) }.max() ?? 0).rounded(.up) + style.columnGap
            for (index, property) in document.properties.enumerated() {
                paragraph(
                    [
                        Piece(text: property.label + "\t", font: labelFont, gray: style.secondaryGray),
                        Piece(text: property.value, font: labelFont, gray: style.textGray),
                    ],
                    before: index == 0 ? style.headingSpacing : style.tightSpacing,
                    headIndent: column,
                    tabs: [column]
                )
            }
        }

        let hasNotes = !document.notes.isEmpty
        let hasMore = hasNotes || !document.subtasks.isEmpty || !document.linkedNotes.isEmpty
        if !document.properties.isEmpty, hasMore {
            rule(before: style.headingSpacing)
        }
        if hasNotes {
            add(MarkdownBlocks.blocks(in: document.notes), firstBefore: document.properties.isEmpty ? style.sectionSpacing : style.headingSpacing)
        }

        if !document.subtasks.isEmpty {
            sectionHeading(document.subtasksHeading)
            let font = Fonts.regular(style.bodySize)
            for step in document.subtasks {
                paragraph(
                    [
                        Piece(text: (step.isCompleted ? style.doneBox : style.openBox) + "\t", font: font, gray: style.secondaryGray),
                        Piece(text: step.title, font: font, gray: step.isCompleted ? style.secondaryGray : style.textGray),
                    ],
                    before: style.tightSpacing,
                    headIndent: style.listMarkWidth,
                    tabs: [style.listMarkWidth]
                )
            }
        }

        if !document.linkedNotes.isEmpty {
            sectionHeading(document.linkedNotesHeading)
            for (index, note) in document.linkedNotes.enumerated() {
                guard let body = note.body else {
                    paragraph([Piece(text: note.title, font: Fonts.regular(style.bodySize), gray: style.textGray)], before: style.tightSpacing)
                    continue
                }
                paragraph(
                    [Piece(text: note.title, font: Fonts.semibold(style.noteTitleSize), gray: style.textGray)],
                    before: index == 0 ? style.paragraphSpacing : style.headingSpacing,
                    extra: [Key.keepWithNext: true]
                )
                add(MarkdownBlocks.blocks(in: body), firstBefore: style.paragraphSpacing)
            }
        }
        return text
    }

    // MARK: - Blocks

    private func add(_ blocks: [MarkdownBlock], firstBefore: CGFloat) {
        var previousWasListItem = false
        var imageCountBefore = imageCount
        for (index, block) in blocks.enumerated() {
            var isListItem = false
            var before = style.paragraphSpacing
            if case .listItem = block {
                isListItem = true
                if previousWasListItem { before = style.tightSpacing }
            } else if case .heading = block {
                before = style.headingSpacing
            }
            // A picture keeps a little more room from the text above and below it.
            if imageCount > imageCountBefore { before = max(before, style.imageSpacing) }
            imageCountBefore = imageCount
            if index == 0 { before = firstBefore }
            previousWasListItem = isListItem

            switch block {
            case let .paragraph(runs):
                paragraph(pieces(runs, size: style.bodySize), before: before)
            case let .heading(level, runs):
                paragraph(
                    pieces(runs, size: style.headingSize(level: level), allBold: true),
                    before: before,
                    extra: [Key.keepWithNext: true]
                )
            case let .listItem(mark, level, runs):
                let font = Fonts.regular(style.bodySize)
                let marker = mark == "☐" ? style.openBox : mark == "☑" ? style.doneBox : mark
                let indent = CGFloat(level) * style.listIndent
                // A long number ("12.") gets the room it needs.
                let textStart = indent + max(style.listMarkWidth, (width(of: marker, font: font) + style.tightSpacing).rounded(.up))
                paragraph(
                    [Piece(text: marker + "\t", font: font, gray: style.secondaryGray)] + pieces(runs, size: style.bodySize),
                    before: before,
                    firstIndent: indent,
                    headIndent: textStart,
                    tabs: [textStart]
                )
            case let .quote(runs):
                paragraph(
                    pieces(runs, size: style.bodySize),
                    before: before,
                    firstIndent: style.quoteIndent,
                    headIndent: style.quoteIndent,
                    extra: [Key.quote: true]
                )
            case let .code(code):
                guard !code.isEmpty else { continue }
                paragraph(
                    [Piece(text: code, font: Fonts.make(size: style.codeSize, code: true), gray: style.textGray)],
                    before: before
                )
            case .rule:
                rule(before: before)
            case let .image(name, id):
                if let image = assets.images[id].flatMap(placed) {
                    self.image(image, link: nil, before: before)
                } else {
                    // An image that is not there or cannot be read: its name, as before plan 018.
                    paragraph([Piece(text: name, font: Fonts.regular(style.bodySize), gray: style.textGray)], before: before)
                }
            case let .webAddress(text, address):
                let stored = assets.addresses[address]
                if let image = stored?.image.flatMap(placed) {
                    self.image(image, link: address, before: before)
                    continue
                }
                // The title over the address — the user's own text first, then the page's stored
                // title; a bare address without either stays one line. No card on paper.
                let title = [text, stored?.title].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty }
                var pieces: [Piece] = []
                if let title {
                    pieces.append(Piece(text: title + "\n", font: Fonts.regular(style.bodySize), gray: style.textGray, link: address))
                    pieces.append(Piece(text: address, font: Fonts.regular(style.smallSize), gray: style.secondaryGray, link: address))
                } else {
                    pieces.append(Piece(text: address, font: Fonts.regular(style.bodySize), gray: style.textGray, link: address))
                }
                paragraph(pieces, before: before)
            }
        }
    }

    /// `data` as an image that fits the page: as wide as the text at most, and no taller than a
    /// share of the page, so it always finds room on one.
    private func placed(_ data: Data) -> PlacedImage? {
        PlacedImage.make(
            from: data, width: contentSize.width, maxHeight: (contentSize.height * style.imageMaxHeightShare).rounded(.down),
            maxPixels: style.imageMaxPixels, quality: style.imageQuality
        )
    }

    /// A line that is as tall as `image` and holds only its place; the renderer draws it there.
    private func image(_ image: PlacedImage, link: String?, before: CGFloat) {
        imageCount += 1
        paragraph(
            [Piece(text: "\u{FFFC}", font: Fonts.regular(style.bodySize), gray: style.textGray, link: link, image: image)],
            before: max(before, style.imageSpacing),
            lineHeight: image.size.height
        )
    }

    private func pieces(_ runs: [MarkdownRun], size: CGFloat, allBold: Bool = false) -> [Piece] {
        runs.map { run in
            Piece(
                text: run.text,
                font: Fonts.make(
                    size: run.isCode ? min(size, style.codeSize + (size - style.bodySize)) : size,
                    bold: allBold || run.isBold,
                    italic: run.isItalic,
                    code: run.isCode
                ),
                gray: style.textGray,
                isStruck: run.isStruck,
                link: run.link
            )
        }
    }

    private func sectionHeading(_ title: String) {
        paragraph(
            [Piece(text: title, font: Fonts.regular(style.smallSize), gray: style.secondaryGray)],
            before: style.sectionSpacing,
            extra: [Key.keepWithNext: true]
        )
    }

    /// A thin line across the page: a nearly empty line that the renderer draws a rule on.
    private func rule(before: CGFloat) {
        paragraph(
            [Piece(text: " ", font: Fonts.regular(1), gray: style.ruleGray)],
            before: before,
            lineSpacing: 0,
            extra: [Key.rule: true]
        )
    }

    // MARK: - Paragraphs

    private func paragraph(
        _ pieces: [Piece],
        before: CGFloat,
        firstIndent: CGFloat = 0,
        headIndent: CGFloat = 0,
        tabs: [CGFloat] = [],
        lineSpacing: CGFloat? = nil,
        lineHeight fixedLineHeight: CGFloat? = nil,
        extra: [NSAttributedString.Key: Any] = [:]
    ) {
        let isFirst = text.length == 0
        if !isFirst {
            // The line break ends the paragraph above and is measured with it: it takes
            // that paragraph's attributes, or its last line would get the default font's height.
            text.append(NSAttributedString(string: "\n", attributes: text.attributes(at: text.length - 1, effectiveRange: nil)))
        }
        let start = text.length
        for piece in pieces {
            // A line break inside a paragraph must not start a new one: the paragraph's
            // spacing and indents belong to all of its lines.
            let string = piece.text
                .replacingOccurrences(of: "\r\n", with: "\u{2028}")
                .replacingOccurrences(of: "\n", with: "\u{2028}")
            var attributes: [NSAttributedString.Key: Any] = [
                Key.font: piece.font,
                Key.color: CGColor(gray: piece.gray, alpha: 1),
            ]
            if piece.isStruck { attributes[Key.struck] = true }
            if let link = piece.link { attributes[Key.link] = link }
            if let image = piece.image, let delegate = image.runDelegate {
                attributes[Key.image] = image
                attributes[Key.runDelegate] = delegate
            }
            text.append(NSAttributedString(string: string, attributes: attributes))
        }
        var attributes = extra
        // Every line of the paragraph is as tall as its own font makes it: a check mark, an
        // emoji or a symbol taken from another font must not push the lines apart.
        let lineHeight = fixedLineHeight
            ?? pieces.first.map { (CTFontGetAscent($0.font) + CTFontGetDescent($0.font) + CTFontGetLeading($0.font)).rounded(.up) } ?? 0
        attributes[Key.paragraph] = Self.paragraphStyle(
            firstIndent: firstIndent,
            headIndent: headIndent,
            before: isFirst ? 0 : before,
            lineHeight: lineHeight,
            lineSpacing: lineSpacing ?? style.lineSpacing,
            tabs: tabs
        )
        // The paragraph's attributes also cover the line break before it, which belongs to
        // the paragraph above for Core Text — only its own characters are marked.
        text.addAttributes(attributes, range: NSRange(location: start, length: text.length - start))
    }

    private func width(of string: String, font: CTFont) -> CGFloat {
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: [Key.font: font]))
        return CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
    }

    private static func paragraphStyle(
        firstIndent: CGFloat, headIndent: CGFloat, before: CGFloat, lineHeight: CGFloat, lineSpacing: CGFloat,
        tabs: [CGFloat]
    ) -> CTParagraphStyle {
        // Core Text reads each value through a pointer while the style is being made.
        var values: [CGFloat] = [firstIndent, headIndent, before, lineHeight, lineHeight, lineSpacing]
        let specs: [CTParagraphStyleSpecifier] = [
            .firstLineHeadIndent, .headIndent, .paragraphSpacingBefore, .minimumLineHeight, .maximumLineHeight,
            .lineSpacingAdjustment,
        ]
        var tabStops = tabs.map { CTTextTabCreate(.left, Double($0), nil) } as CFArray
        return values.withUnsafeMutableBufferPointer { values in
            withUnsafePointer(to: &tabStops) { tabStops in
                var settings = specs.enumerated().map { index, spec in
                    CTParagraphStyleSetting(spec: spec, valueSize: MemoryLayout<CGFloat>.size, value: values.baseAddress! + index)
                }
                settings.append(CTParagraphStyleSetting(spec: .tabStops, valueSize: MemoryLayout<CFArray>.size, value: tabStops))
                return CTParagraphStyleCreate(settings, settings.count)
            }
        }
    }
}
