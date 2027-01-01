import Core
import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import Testing
import UniformTypeIdentifiers
@testable import Export

/// The PDF of a task, read back with PDFKit (plan 006, step 5).
@Suite struct TaskPDFRendererTests {
    static let a4 = CGSize(width: 595, height: 842)

    /// The brand's logo file in the repository.
    static let logoURL = URL(filePath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "Brand/logo-mark.svg")

    static func logo() throws -> LogoMark {
        try #require(LogoMark(svg: Data(contentsOf: logoURL)))
    }

    static let short = TaskDocument(
        createdOn: "27 noyabr 2026",
        title: "Rüblük hesabatı göndər",
        properties: [
            .init(label: "Deadline", value: "5 dekabr 2026, 15:00"),
            .init(label: "Prioritet", value: "Yüksək"),
            .init(label: "Teqlər", value: "görüş, rüblük"),
        ],
        notes: "Şöbə üçün **əməliyyat** planı: ığİ, Əə, Öö, Üü, Çç, Şş, Ğğ.\n\n- Gəlir cədvəli\n- Xərc cədvəli",
        subtasksHeading: "Alt-tasklar",
        subtasks: [.init(title: "Rəqəmləri yığ", isCompleted: true), .init(title: "Layihəni yaz", isCompleted: false)],
        linkedNotesHeading: "Əlaqəli notlar",
        linkedNotes: [.init(title: "Görüş qeydləri", body: nil)]
    )

    func pdf(_ document: TaskDocument, pageSize: CGSize = a4, logo: LogoMark? = nil) throws -> PDFDocument {
        let data = TaskPDFRenderer(pageSize: pageSize, logo: logo, creator: "DeskMate").render(document)
        return try #require(PDFDocument(data: data))
    }

    /// The text of the whole document, with line breaks as spaces.
    func text(_ pdf: PDFDocument) -> String {
        (pdf.string ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    @Test func aShortTaskIsOnePageWithAllItsText() throws {
        let pdf = try pdf(Self.short, logo: Self.logo())
        #expect(pdf.pageCount == 1)
        let text = text(pdf)
        for expected in [
            "27 noyabr 2026", "Rüblük hesabatı göndər", "Deadline", "5 dekabr 2026, 15:00", "Prioritet", "Yüksək",
            "Teqlər", "görüş, rüblük", "Gəlir cədvəli", "Xərc cədvəli", "Alt-tasklar", "Rəqəmləri yığ",
            "Layihəni yaz", "Əlaqəli notlar", "Görüş qeydləri",
        ] {
            #expect(text.contains(expected), "missing: \(expected)")
        }
        // One page has no page number.
        #expect(!text.contains("1 / 1"))
    }

    @Test func azerbaijaniLettersSurvive() throws {
        let text = text(try pdf(Self.short))
        #expect(text.contains("Şöbə üçün əməliyyat planı: ığİ, Əə, Öö, Üü, Çç, Şş, Ğğ."))
    }

    @Test func markdownMarksAreNotInTheDocument() throws {
        let text = text(try pdf(Self.short))
        #expect(!text.contains("**"))
        #expect(text.contains("• Gəlir cədvəli"))
    }

    @Test func strikethroughLosesItsMarks() throws {
        let document = TaskDocument(
            createdOn: "27 noyabr 2026",
            title: "Plan",
            properties: [],
            notes: "Plan ~~köhnə~~ yenidir\n\n- [x] ~~bitib~~",
            subtasksHeading: "Alt-tasklar",
            subtasks: [],
            linkedNotesHeading: "Əlaqəli notlar",
            linkedNotes: []
        )
        let text = text(try pdf(document))
        #expect(!text.contains("~~"))
        #expect(text.contains("Plan köhnə yenidir"))
        #expect(text.contains("bitib"))
    }

    @Test func pageSizeComesFromTheCaller() throws {
        let letter = CGSize(width: 612, height: 792)
        let bounds = try #require(try pdf(Self.short, pageSize: letter).page(at: 0)).bounds(for: .mediaBox)
        #expect(bounds.size == letter)
        let a4Bounds = try #require(try pdf(Self.short).page(at: 0)).bounds(for: .mediaBox)
        #expect(a4Bounds.size == Self.a4)
    }

    @Test func titleAndCreatorAreInTheFile() throws {
        let attributes = try #require(try pdf(Self.short).documentAttributes)
        #expect(attributes[PDFDocumentAttribute.titleAttribute] as? String == "Rüblük hesabatı göndər")
        #expect(attributes[PDFDocumentAttribute.creatorAttribute] as? String == "DeskMate")
    }

    @Test func aLongTaskRunsOverSeveralNumberedPages() throws {
        let paragraph = "Uzun qeydin bir abzası: rəqəmlər yoxlanılır, cədvəllər yenilənir və nəticə yazılır.\n\n"
        let long = TaskDocument(
            createdOn: "27 noyabr 2026",
            title: "Uzun task",
            notes: (1...120).map { "\($0). abzas — \(paragraph)" }.joined() + "SON SƏTİR",
            subtasksHeading: "Alt-tasklar"
        )
        let pdf = try pdf(long, logo: Self.logo())
        #expect(pdf.pageCount > 2)
        for index in 0..<pdf.pageCount {
            let page = try #require(pdf.page(at: index)?.string)
            #expect(page.contains("\(index + 1) / \(pdf.pageCount)"), "page \(index + 1) has no number")
        }
        // Nothing is lost between pages.
        let text = text(pdf)
        for number in [1, 60, 120] { #expect(text.contains("\(number). abzas")) }
        #expect(text.contains("SON SƏTİR"))
        // The date is on the first page only.
        #expect(pdf.page(at: 0)?.string?.contains("27 noyabr 2026") == true)
        #expect(pdf.page(at: 1)?.string?.contains("27 noyabr 2026") == false)
    }

    @Test func emptyPartsLeaveNothingBehind() throws {
        let bare = TaskDocument(
            createdOn: "November 27, 2026", title: "Only a title",
            subtasksHeading: "Subtasks", linkedNotesHeading: "Linked notes"
        )
        let actual = text(try pdf(bare))
        // Only the date and the title, in whichever order the reader lists them.
        #expect(actual.contains("November 27, 2026") && actual.contains("Only a title"), "got: \(actual)")
        #expect(actual.count == "November 27, 2026 Only a title".count, "got: \(actual)")
    }

    @Test func linkedNotesInFullHaveTheirText() throws {
        var document = Self.short
        document = TaskDocument(
            createdOn: document.createdOn, title: document.title,
            linkedNotesHeading: "Əlaqəli notlar",
            linkedNotes: [.init(title: "Görüş qeydləri", body: "Büdcə **razılaşdırıldı**.\n\n> Yekun rəqəmlər cümə günü.")]
        )
        let text = text(try pdf(document))
        #expect(text.contains("Əlaqəli notlar Görüş qeydləri Büdcə razılaşdırıldı. Yekun rəqəmlər cümə günü."))
    }

    @Test func aHeadingIsNotLeftAloneAtTheBottomOfAPage() throws {
        // Fill the first page line by line until a heading would be its last line.
        for lines in 20...60 {
            let notes = (1...lines).map { "Sətir \($0)" }.joined(separator: "\n\n") + "\n\n## Ayrı başlıq\n\nBaşlığın mətni"
            let pdf = try pdf(TaskDocument(createdOn: "", title: "Task", notes: notes))
            guard pdf.pageCount == 2, let first = pdf.page(at: 0)?.string else { continue }
            #expect(!first.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("Ayrı başlıq"), "\(lines) lines")
        }
    }

    // MARK: - Logo

    @Test func theBrandFileIsReadAsShapesWithItsColor() throws {
        let logo = try Self.logo()
        #expect(logo.size == CGSize(width: 588, height: 360))
        #expect(logo.shapes == [
            .circle(center: CGPoint(x: 78, y: 180), radius: 78),
            .circle(center: CGPoint(x: 322, y: 180), radius: 78),
            .rect(CGRect(x: 494, y: 0, width: 94, height: 360), cornerRadius: 47),
        ])
        // #4B3FD6
        let brand: [CGFloat] = [75, 63, 214].map { $0 / 255 }
        #expect(logo.color == brand)
        let height = logo.height(forWidth: 28)
        #expect(height > 17.14 && height < 17.15)
    }

    @Test func aFileWithoutShapesIsNotALogo() {
        #expect(LogoMark(svg: Data("<svg viewBox=\"0 0 10 10\"></svg>".utf8)) == nil)
        #expect(LogoMark(svg: Data("not an svg".utf8)) == nil)
    }

    @Test func theLogoIsDrawnAsPathsNotAsAnImage() throws {
        let withLogo = TaskPDFRenderer(pageSize: Self.a4, logo: try Self.logo()).render(Self.short)
        let page = try #require(CGPDFDocument(CGDataProvider(data: withLogo as CFData)!)?.page(at: 1))
        // No image objects on the page: the mark stays sharp at any zoom.
        var resources: CGPDFDictionaryRef?
        var xObjects: CGPDFDictionaryRef?
        let dictionary = try #require(page.dictionary)
        #expect(CGPDFDictionaryGetDictionary(dictionary, "Resources", &resources))
        #expect(!CGPDFDictionaryGetDictionary(try #require(resources), "XObject", &xObjects))
        // And it is there: the page with a logo has more drawing than the one without.
        let without = TaskPDFRenderer(pageSize: Self.a4).render(Self.short)
        #expect(withLogo.count > without.count)
    }
}

/// Images and links in a document's PDF (plan 018, steps 2–3).
@Suite struct PDFImagesAndLinksTests {
    static let a4 = TaskPDFRendererTests.a4

    /// An invented picture: bands of color, `width` × `height` pixels, as PNG or JPEG.
    static func picture(_ width: Int, _ height: Int, type: UTType = .png) throws -> Data {
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        for band in 0..<8 {
            context.setFillColor(CGColor(srgbRed: CGFloat(band) / 8, green: 0.5, blue: 1 - CGFloat(band) / 8, alpha: 1))
            context.fill(CGRect(x: band * width / 8, y: 0, width: width / 8 + 1, height: height))
        }
        let output = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(output, type.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try #require(context.makeImage()), nil)
        #expect(CGImageDestinationFinalize(destination))
        return output as Data
    }

    struct ImageObject: Equatable {
        var width: Int
        var height: Int
        var filter: String?
    }

    /// The image objects of each page of a PDF.
    static func images(in data: Data) throws -> [[ImageObject]] {
        let document = try #require(CGPDFDocument(CGDataProvider(data: data as CFData)!))
        return try (1...document.numberOfPages).map { number in
            let dictionary = try #require(document.page(at: number)?.dictionary)
            var resources: CGPDFDictionaryRef?
            var xObjects: CGPDFDictionaryRef?
            guard CGPDFDictionaryGetDictionary(dictionary, "Resources", &resources), let resources,
                  CGPDFDictionaryGetDictionary(resources, "XObject", &xObjects), let xObjects
            else { return [] }
            var found: [ImageObject] = []
            CGPDFDictionaryApplyBlock(xObjects, { _, object, _ in
                var stream: CGPDFStreamRef?
                guard CGPDFObjectGetValue(object, .stream, &stream), let stream, let info = CGPDFStreamGetDictionary(stream) else { return true }
                var subtype: UnsafePointer<CChar>?
                guard CGPDFDictionaryGetName(info, "Subtype", &subtype), let subtype, String(cString: subtype) == "Image" else { return true }
                var width: CGPDFInteger = 0
                var height: CGPDFInteger = 0
                CGPDFDictionaryGetInteger(info, "Width", &width)
                CGPDFDictionaryGetInteger(info, "Height", &height)
                var filter: UnsafePointer<CChar>?
                CGPDFDictionaryGetName(info, "Filter", &filter)
                found.append(ImageObject(width: width, height: height, filter: filter.map { String(cString: $0) }))
                return true
            }, nil)
            return found
        }
    }

    func render(_ notes: String, _ assets: DocumentAssets = DocumentAssets(), pageSize: CGSize = a4) -> Data {
        let document = TaskDocument(createdOn: "29 noyabr 2026", title: "Kitabdan qeydlər", notes: notes)
        return TaskPDFRenderer(pageSize: pageSize).render(document, assets: assets)
    }

    func text(_ data: Data) throws -> String {
        (try #require(PDFDocument(data: data)).string ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// The addresses of the link areas of each page.
    func links(_ data: Data) throws -> [[String]] {
        let document = try #require(PDFDocument(data: data))
        return (0..<document.pageCount).map { index in
            (document.page(at: index)?.annotations ?? []).compactMap { annotation in
                (annotation.url ?? (annotation.action as? PDFActionURL)?.url)?.absoluteString
            }
        }
    }

    let id = UUID()
    var imageLine: String { "![Sxem.png](deskmate:\(id.uuidString))" }

    @Test func anImageAloneOnItsLineIsDrawnInPlaceOfItsName() throws {
        let data = render("Əvvəl\n\n\(imageLine)\n\nSonra", DocumentAssets(images: [id: try Self.picture(400, 200)]))
        #expect(try Self.images(in: data) == [[.init(width: 400, height: 200, filter: "FlateDecode")]])
        let text = try text(data)
        #expect(text.contains("Əvvəl") && text.contains("Sonra"))
        #expect(!text.contains("Sxem.png"))
    }

    @Test func anImageThatIsNotThereOrCannotBeReadIsItsName() throws {
        for assets in [DocumentAssets(), DocumentAssets(images: [id: Data("not an image".utf8)])] {
            let data = render("Əvvəl\n\n\(imageLine)", assets)
            #expect(try Self.images(in: data) == [[]])
            #expect(try text(data).contains("Sxem.png"))
        }
    }

    @Test func aLargePictureIsMadeSmallerAndAPhotoStaysJPEG() throws {
        let photo = render(imageLine, DocumentAssets(images: [id: try Self.picture(4000, 3000, type: .jpeg)]))
        #expect(try Self.images(in: photo) == [[.init(width: 1600, height: 1200, filter: "DCTDecode")]])
        let screenshot = render(imageLine, DocumentAssets(images: [id: try Self.picture(3000, 4000)]))
        #expect(try Self.images(in: screenshot) == [[.init(width: 1200, height: 1600, filter: "FlateDecode")]])
        // A small picture keeps every pixel it has.
        let small = render(imageLine, DocumentAssets(images: [id: try Self.picture(320, 240, type: .jpeg)]))
        #expect(try Self.images(in: small) == [[.init(width: 320, height: 240, filter: "DCTDecode")]])
    }

    @Test func anImageIsNeverLargerThanItIsNorThanThePageAllows() throws {
        let style = PDFStyle()
        let width = Self.a4.width - 2 * style.margin
        let maxHeight = ((Self.a4.height - 2 * style.margin) * style.imageMaxHeightShare).rounded(.down)
        func size(_ pixelWidth: Int, _ pixelHeight: Int) throws -> CGSize {
            try #require(PlacedImage.make(
                from: try Self.picture(pixelWidth, pixelHeight), width: width, maxHeight: maxHeight, maxPixels: 1600, quality: 0.85
            )).size
        }
        #expect(try size(200, 100) == CGSize(width: 200, height: 100))
        // Wider than the text: as wide as the text, in proportion.
        #expect(try size(966, 400) == CGSize(width: 483, height: 200))
        // Taller than half the page: as tall as that.
        let tall = try size(300, 3000)
        #expect(tall.height == maxHeight)
        #expect(abs(tall.width - maxHeight / 10) <= 1)
    }

    @Test func aTallImageStaysOnOnePageAndOneWithoutRoomMovesToTheNext() throws {
        let tall = render("Mətn\n\n\(imageLine)\n\nSonra", DocumentAssets(images: [id: try Self.picture(300, 3000)]))
        #expect(try Self.images(in: tall).map(\.count) == [1])
        // Enough text to leave less than the image's height on the first page.
        let paragraphs = (1...16).map { "Abzas \($0): rəqəmlər yoxlanılır, cədvəllər yenilənir, nəticə qısa yazılır və şöbəyə göndərilir." }
            .joined(separator: "\n\n")
        let moved = render("\(paragraphs)\n\n\(imageLine)\n\nSonda", DocumentAssets(images: [id: try Self.picture(600, 800)]))
        #expect(try Self.images(in: moved).map(\.count) == [0, 1])
        #expect(try text(moved).contains("Sonda"))
    }

    @Test func aDocumentWithoutImagesIsAsItWas() throws {
        let plain = TaskPDFRenderer(pageSize: Self.a4).render(TaskPDFRendererTests.short)
        let withAssets = TaskPDFRenderer(pageSize: Self.a4).render(
            TaskPDFRendererTests.short, assets: DocumentAssets(images: [id: try Self.picture(40, 40)])
        )
        #expect(try Self.images(in: plain) == [[]] && Self.images(in: withAssets) == [[]])
        #expect(try text(plain) == text(withAssets))
    }

    @Test func aFullLinkedNoteShowsItsImagesToo() throws {
        let document = TaskDocument(
            createdOn: "29 noyabr 2026", title: "Hesabat", linkedNotesHeading: "Əlaqəli notlar",
            linkedNotes: [.init(title: "Görüş", body: "Lövhə:\n\(imageLine)")]
        )
        let data = TaskPDFRenderer(pageSize: Self.a4).render(document, assets: DocumentAssets(images: [id: try Self.picture(200, 100)]))
        #expect(try Self.images(in: data).map(\.count) == [1])
    }

    // MARK: Links

    @Test func linksOpenTheirAddressAndOnlyAllowedOnes() throws {
        let data = render("Bax [sayt](https://example.com/a), https://example.org/b və [poçt](mailto:a@example.com).\n\n[fayl](x.md) [proqram](file:///Applications)")
        #expect(Set(try links(data)[0]) == ["https://example.com/a", "https://example.org/b", "mailto:a@example.com"])
        // The address is still written out (D-062).
        #expect(try text(data).contains("sayt (https://example.com/a)"))
    }

    @Test func anAddressAloneOnItsLineShowsItsStoredTitle() throws {
        let address = "https://example.com/meqale"
        let titled = render("Mətn\n\n\(address)", DocumentAssets(addresses: [address: .init(title: "Məqalənin başlığı")]))
        #expect(try text(titled).contains("Məqalənin başlığı \(address)"))
        #expect(Set(try links(titled)[0]) == [address])
        // The user's own text comes before the stored title; without either, the address alone.
        let own = render("[Öz adım](\(address))", DocumentAssets(addresses: [address: .init(title: "Məqalənin başlığı")]))
        #expect(try text(own).contains("Öz adım \(address)") && !text(own).contains("Məqalənin başlığı"))
        let bare = render(address)
        #expect(try text(bare).contains(address))
        #expect(try links(bare)[0] == [address])
    }

    @Test func anAddressThatIsAnImageIsItsStoredPicture() throws {
        let address = "https://example.com/sxem.png"
        let data = render("Mətn\n\n\(address)", DocumentAssets(addresses: [address: .init(image: try Self.picture(300, 150))]))
        #expect(try Self.images(in: data).map(\.count) == [1])
        #expect(try links(data)[0] == [address])
        #expect(try !text(data).contains("example.com"))
    }
}

/// Writes sample PDFs for a person to look at. Runs only when `DESKMATE_PDF_SAMPLES` names
/// a folder: `DESKMATE_PDF_SAMPLES=/some/folder swift test --filter SamplePDFs`.
@Suite struct SamplePDFs {
    static let folder = ProcessInfo.processInfo.environment["DESKMATE_PDF_SAMPLES"]

    @Test(.enabled(if: folder != nil)) func write() throws {
        let folder = URL(filePath: try #require(Self.folder))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let utc = TimeZone(identifier: "UTC")!
        let now = Date(timeIntervalSince1970: 1_795_773_600)
        let logo = try TaskPDFRendererTests.logo()

        let project = Project(name: "Hesabatlar", createdAt: now)
        let tags = [Tag(name: "görüş", createdAt: now), Tag(name: "rüblük", createdAt: now)]
        let notes = """
            ## Məqsəd

            Rübün **əsas göstəricilərini** bir sənəddə toplamaq və _cümə gününə qədər_ göndərmək.

            - Gəlir və xərc cədvəlləri
            - Şöbələr üzrə müqayisə
              - Əvvəlki rüblə fərq
            - [x] Mənbə fayllar yığılıb
            - [ ] Qrafiklər yenilənməlidir

            ### Qeyd

            Rəqəmlər `v2` faylındandır; mənbə: [daxili səhifə](https://example.com/hesabat).

            > Büdcə bölgüsü hələ təsdiqlənməyib.
            > Yekun rəqəmlər gələn həftə olacaq.

            1. Layihəni yaz
            2. Yoxlamaya göndər

            ---

            ```
            cəm = gəlir - xərc
            ```
            """
        let task = TaskItem(
            title: "Rüblük hesabatı göndər",
            notes: notes,
            deadline: Deadline(day: LocalDay(year: 2026, month: 12, day: 5)!, time: TimeOfDay(hour: 15)),
            priority: .high,
            projectID: project.id,
            createdAt: now
        )
        let subtasks = [
            Subtask(taskID: task.id, title: "Rəqəmləri yığ", completedAt: now, position: 0, createdAt: now),
            Subtask(taskID: task.id, title: "Layihəni yaz", position: 1, createdAt: now),
            Subtask(taskID: task.id, title: "Yoxlamaya göndər", position: 2, createdAt: now),
        ]
        let meeting = Note(
            body: "# Görüş qeydləri\n\nBüdcə bölgüsü razılaşdırıldı, **cümə** gününə qədər yekun rəqəmlər lazımdır.\n\n- Qərarlar: hesabat iki hissədən ibarət olacaq\n- Növbəti görüş gələn həftə\n",
            createdAt: now
        )
        let template = Note(body: "# Hesabat şablonu\n\n1. Giriş\n2. Rəqəmlər\n3. Nəticə\n", createdAt: now.addingTimeInterval(60))
        let library = TaskLibrary(
            tasks: [task], projects: [project], tags: tags,
            tagIDsByTask: [task.id: Set(tags.map(\.id))],
            subtasksByTask: [task.id: subtasks],
            notes: [meeting, template],
            noteIDsByTask: [task.id: [meeting.id, template.id]]
        )
        let plain = TaskItem(title: "Təchizatçıya zəng et", createdAt: now)
        var long = task
        long.notes = (1...45).map { "Abzas \($0): rəqəmlər yoxlanılır, cədvəllər yenilənir, nəticə qısa şəkildə yazılır və şöbəyə göndərilir." }
            .joined(separator: "\n\n") + "\n\n## Nəticə\n\nHesabat hazırdır."

        func write(_ name: String, _ task: TaskItem, _ mode: LinkedNotesInExport, _ language: String, in library: TaskLibrary) throws {
            let document = TaskDocument(
                task: task, library: library, linkedNotes: mode,
                locale: Locale(identifier: language), timeZone: utc, now: now
            )
            let data = TaskPDFRenderer(pageSize: TaskPDFRendererTests.a4, logo: logo, creator: "DeskMate").render(document)
            try data.write(to: folder.appending(path: "\(name).pdf"))
        }
        try write("1-full-task-titles-az", task, .titles, "az", in: library)
        try write("2-full-task-titles-en", task, .titles, "en", in: library)
        try write("3-full-task-full-notes-az", task, .full, "az", in: library)
        try write("4-full-task-no-notes-az", task, .none, "az", in: library)
        try write("5-plain-task-az", plain, .titles, "az", in: TaskLibrary(tasks: [plain]))
        try write("6-long-task-az", long, .titles, "az", in: library)

        // Plan 018: a note with an image, a stored link title and links — invented content.
        let image = UUID()
        let address = "https://example.com/oxu/setir-uzunlugu"
        let reading = Note(
            body: """
                # Kitabdan qeydlər: Nümunə kitab

                ## Birinci fəsil

                Oxumaq üçün saxlanan abzas: sətir nə qədər uzundursa, göz növbəti sətrin əvvəlini bir o qədər çətin tapır. Rahat oxunan sətir təxminən altmış–səksən simvoldur. Mənbə: [nümunə səhifə](https://example.com/menbe).

                > Yaxşı mətn oxucunu yormur.

                ![Sxem.png](deskmate:\(image.uuidString))

                Şəkildən sonrakı abzas. Fayl: [Hesabat.pdf](deskmate:\(UUID().uuidString))

                \(address)

                - [x] Oxu
                - [ ] Qeyd et
                """,
            createdAt: now
        )
        let assets = DocumentAssets(
            images: [image: try PDFImagesAndLinksTests.picture(1200, 600)],
            addresses: [address: .init(title: "Sətrin uzunluğu və oxunaqlılıq")]
        )
        for language in ["az", "en"] {
            let document = TaskDocument(note: reading, locale: Locale(identifier: language), timeZone: utc, now: now)
            let data = TaskPDFRenderer(pageSize: TaskPDFRendererTests.a4, logo: logo, creator: "DeskMate").render(document, assets: assets)
            try data.write(to: folder.appending(path: "7-note-with-image-\(language).pdf"))
        }
    }
}
