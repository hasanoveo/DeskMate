import Foundation

/// What a document needs besides its text to be drawn (plan 018): the bytes of the images its
/// text shows in place, and what is stored about the web addresses that stand alone on a line.
/// The app reads these from the database before a PDF is made — nothing is fetched from the
/// network at that moment.
public struct DocumentAssets: Sendable {
    /// What is stored about a web address (a link preview, plan 016).
    public struct WebAddress: Sendable {
        /// The page's title.
        public var title: String?
        /// The picture itself, when the address is an image.
        public var image: Data?

        public init(title: String? = nil, image: Data? = nil) {
            self.title = title
            self.image = image
        }
    }

    /// The bytes of attachments that are images, by attachment.
    public var images: [UUID: Data]
    /// Stored previews, by address as written in the text.
    public var addresses: [String: WebAddress]

    public init(images: [UUID: Data] = [:], addresses: [String: WebAddress] = [:]) {
        self.images = images
        self.addresses = addresses
    }
}
