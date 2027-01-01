import AppKit
import Core
import ImageIO
import OSLog
import Storage
import UniformTypeIdentifiers

/// Images, files and link previews of the Markdown editors (plan 016): adds what is pasted or
/// dropped, gives the editors the pictures they draw and fetches previews of web addresses.
/// One for the app; editors restyle when something they wait for has arrived (`didLoad`).
@MainActor
final class NoteEmbeds {
    static let shared = NoteEmbeds()
    /// Posted when an image or a preview has arrived: open editors draw it.
    static let didLoad = Notification.Name("NoteEmbedsDidLoad")

    private var attachments: AttachmentRepository?
    private var settings: SettingsStore?
    private var images: [UUID: NSImage] = [:]
    private var missingImages: Set<UUID> = []
    private var previews: [String: LinkPreview] = [:]
    private var fetching: Set<String> = []

    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DeskMate", category: "attachments")

    /// Connects the store to the database. Without one, nothing can be added and nothing is drawn.
    func configure(database: AppDatabase?, settings: SettingsStore) {
        attachments = database.map(AttachmentRepository.init)
        self.settings = settings
    }

    var isAvailable: Bool { attachments != nil }

    // MARK: - Adding

    /// What could be added from a pasteboard: Markdown lines to insert, and the names of files
    /// left out for being too large.
    struct Added {
        var lines: [String] = []
        var tooLarge: [String] = []
    }

    /// Adds the files of a pasteboard (Finder files, or an image with no text beside it).
    func add(from pasteboard: NSPasteboard) -> Added {
        var added = Added()
        guard let attachments else { return added }
        let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        if !urls.isEmpty {
            for url in urls {
                let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey, .contentTypeKey])
                if values?.isDirectory == true { continue }
                if let size = values?.fileSize, size > Attachment.maxByteCount {
                    added.tooLarge.append(url.lastPathComponent)
                    continue
                }
                guard let data = try? Data(contentsOf: url) else { continue }
                let type = values?.contentType ?? UTType(filenameExtension: url.pathExtension) ?? .data
                add(data, name: url.lastPathComponent, type: type, into: &added, attachments: attachments)
            }
            return added
        }
        if let png = pasteboard.data(forType: .png) {
            add(png, name: Self.imageName(extension: "png"), type: .png, into: &added, attachments: attachments)
        } else if let tiff = pasteboard.data(forType: .tiff),
                  let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            add(png, name: Self.imageName(extension: "png"), type: .png, into: &added, attachments: attachments)
        }
        return added
    }

    private func add(_ data: Data, name: String, type: UTType, into added: inout Added, attachments: AttachmentRepository) {
        do {
            let attachment = try attachments.add(data, name: name, typeIdentifier: type.identifier)
            let isImage = type.conforms(to: .image) && NSImage(data: data) != nil
            added.lines.append(AttachmentReference.markdown(for: attachment, asImage: isImage))
        } catch AttachmentError.tooLarge {
            added.tooLarge.append(name)
        } catch {
            Self.logger.error("Adding a file failed: \(error.localizedDescription, privacy: .private)")
        }
    }

    /// "Image 2026-11-29 18.30.png", in the interface language.
    private static func imageName(extension ext: String) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        return String(localized: "Image \(formatter.string(from: .now))") + ".\(ext)"
    }

    // MARK: - Drawing

    /// The picture of an attachment, read once and kept.
    func image(for id: UUID) -> NSImage? {
        if let image = images[id] { return image }
        guard !missingImages.contains(id), let attachments else { return nil }
        guard let data = try? attachments.data(id: id), let image = NSImage(data: data) else {
            missingImages.insert(id)
            return nil
        }
        images[id] = image
        return image
    }

    /// What a web address alone on its line is drawn as.
    enum WebEmbed {
        case image(NSImage)
        case card(title: String?, host: String, image: NSImage?)
    }

    /// A web address's preview; `nil` draws it as a plain link — while it is fetched, when the
    /// site gave nothing, or when previews are off in Settings.
    func webEmbed(for address: String) -> WebEmbed? {
        guard settings?.linkPreviews == true, let attachments else { return nil }
        if previews[address] == nil, let stored = try? attachments.preview(url: address) {
            previews[address] = stored
        }
        guard let preview = previews[address] else {
            fetch(address)
            return nil
        }
        if preview.isEmpty {
            // A failed fetch is tried again the next day.
            if preview.fetchedAt.addingTimeInterval(24 * 3600) < .now { fetch(address) }
            return nil
        }
        let image = preview.imageID.flatMap { image(for: $0) }
        if preview.isImage { return image.map(WebEmbed.image) }
        return .card(title: preview.title, host: URL(string: address)?.host() ?? address, image: image)
    }

    private func fetch(_ address: String) {
        guard let attachments, !fetching.contains(address), let url = URL(string: address) else { return }
        fetching.insert(address)
        Task { [weak self] in
            let found = await LinkPreviewFetcher.fetch(url)
            guard let self else { return }
            fetching.remove(address)
            do {
                previews[address] = try attachments.savePreview(
                    url: address, title: found.title, image: found.image, isImage: found.isImage
                )
            } catch {
                Self.logger.error("Saving a preview failed: \(error.localizedDescription, privacy: .private)")
                return
            }
            NotificationCenter.default.post(name: Self.didLoad, object: nil)
        }
    }

    // MARK: - Documents (plan 018)

    /// What a document's PDF draws besides text: its images and what is stored about its web
    /// addresses. Read from the database only — nothing is fetched while a note is shared. With
    /// link previews off in Settings an address stays the plain link the editor shows.
    func assets(for embeds: [MarkdownEmbed.Kind]) -> DocumentAssets {
        var assets = DocumentAssets()
        guard let attachments else { return assets }
        for embed in embeds {
            switch embed {
            case let .image(id):
                guard assets.images[id] == nil, let data = try? attachments.data(id: id) else { continue }
                assets.images[id] = data
            case let .webAddress(address):
                guard settings?.linkPreviews == true, assets.addresses[address] == nil,
                      let preview = try? attachments.preview(url: address), !preview.isEmpty
                else { continue }
                let image = preview.isImage ? preview.imageID.flatMap { try? attachments.data(id: $0) } : nil
                assets.addresses[address] = DocumentAssets.WebAddress(title: preview.title, image: image)
            }
        }
        return assets
    }

    /// A file as it goes along with a mail: the name it was added with and its bytes.
    func file(_ id: UUID) -> (name: String, data: Data)? {
        guard let attachments, let attachment = try? attachments.attachment(id: id), let data = try? attachments.data(id: id)
        else { return nil }
        return (attachment.name, data)
    }

    // MARK: - Opening and saving

    /// Opens an attachment in its default app, from a copy in the app's temporary folder.
    func open(_ id: UUID) {
        guard let url = temporaryCopy(of: id) else { return }
        NSWorkspace.shared.open(url)
    }

    /// A copy of an attachment in the app's temporary folder, for Quick Look (plan 020).
    func previewURL(_ id: UUID) -> URL? {
        temporaryCopy(of: id)
    }

    /// Lets the user save a copy of an attachment where they want it.
    func save(_ id: UUID, from window: NSWindow?) {
        guard let attachments, let attachment = try? attachments.attachment(id: id) else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = attachment.name
        let write: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .OK, let url = panel.url, let data = try? attachments.data(id: id) else { return }
            do {
                try data.write(to: url, options: .atomic)
            } catch {
                Self.logger.error("Saving a file failed: \(error.localizedDescription, privacy: .private)")
            }
        }
        if let window { panel.beginSheetModal(for: window, completionHandler: write) } else { write(panel.runModal()) }
    }

    private func temporaryCopy(of id: UUID) -> URL? {
        guard let attachments, let attachment = try? attachments.attachment(id: id), let data = try? attachments.data(id: id)
        else { return nil }
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "Opened", directoryHint: .isDirectory)
            .appending(path: id.uuidString, directoryHint: .isDirectory)
        let name = attachment.name.replacingOccurrences(of: "/", with: "-")
        let url = folder.appending(path: name.isEmpty ? id.uuidString : name, directoryHint: .notDirectory)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if !FileManager.default.fileExists(atPath: url.path) { try data.write(to: url) }
            return url
        } catch {
            Self.logger.error("Opening a file failed: \(error.localizedDescription, privacy: .private)")
            return nil
        }
    }
}

/// Opens what a link in an editor points to: a web address in the browser, an attachment in its
/// default app (plan 016).
enum NoteLinkOpener {
    @MainActor
    static func open(_ url: URL) {
        if let id = AttachmentReference.id(fromTarget: url.absoluteString) {
            NoteEmbeds.shared.open(id)
        } else {
            NSWorkspace.shared.open(url)
        }
    }
}

/// Asks a site for what its preview card shows (plan 016): no cookies, no cache, a common
/// browser name and nothing about the user; at most 1 MB of the page and 10 MB of a picture.
enum LinkPreviewFetcher {
    struct Found: Sendable {
        var title: String?
        var image: (data: Data, typeIdentifier: String)?
        var isImage = false
    }

    static let pageLimit = 1024 * 1024
    static let imageLimit = 10 * 1024 * 1024
    /// Longest side of a card's picture and of an image address, in pixels.
    static let cardPixels = 400
    static let imagePixels = 2000

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 10
        configuration.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko)",
        ]
        return URLSession(configuration: configuration)
    }()

    static func fetch(_ url: URL) async -> Found {
        var found = Found()
        // A page is read up to 1 MB, an image up to 10 MB.
        guard let (data, response) = await read(url, limit: { isImage($0) ? imageLimit : pageLimit }) else { return found }
        if isImage(response) {
            guard let picture = scaled(data, maxPixels: imagePixels) else { return found }
            found.image = picture
            found.isImage = true
            return found
        }
        guard response.mimeType?.lowercased().contains("html") == true else { return found }
        let html = String(decoding: data, as: UTF8.self)
        let page = LinkPreviewParser.parse(html: html, baseURL: response.url ?? url)
        found.title = page.title
        if let imageURL = page.imageURL, let (bytes, imageResponse) = await read(imageURL, limit: { _ in imageLimit }),
           isImage(imageResponse) {
            found.image = scaled(bytes, maxPixels: cardPixels)
        }
        return found
    }

    private static func isImage(_ response: URLResponse) -> Bool {
        response.mimeType?.lowercased().hasPrefix("image/") == true
    }

    /// Up to `limit` bytes of a response (the limit may depend on what the response is); `nil`
    /// when it failed or was not a success.
    private static func read(_ url: URL, limit: (URLResponse) -> Int) async -> (Data, URLResponse)? {
        guard ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return nil }
        do {
            let (bytes, response) = try await session.bytes(from: url)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return nil }
            let limit = limit(response)
            var data = Data()
            for try await byte in bytes {
                data.append(byte)
                if data.count >= limit { break }
            }
            return (data, response)
        } catch {
            return nil
        }
    }

    /// The picture made smaller when it is larger than `maxPixels` on its longest side, as JPEG
    /// (PNG when it has transparency).
    private static func scaled(_ data: Data, maxPixels: Int) -> (data: Data, typeIdentifier: String)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: maxPixels,
              ] as CFDictionary)
        else { return nil }
        let hasAlpha = ![.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo)
        let type: UTType = hasAlpha ? .png : .jpeg
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, type.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return (output as Data, type.identifier)
    }
}
