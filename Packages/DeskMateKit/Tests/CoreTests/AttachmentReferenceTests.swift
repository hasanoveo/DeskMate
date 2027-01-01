import Foundation
import Testing
@testable import Core

/// How texts point to attachments (plan 016).
@Suite struct AttachmentReferenceTests {
    let file = Attachment(name: "Hesabat [son].pdf", typeIdentifier: "com.adobe.pdf", byteCount: 10, createdAt: .now)

    @Test func markdownForImagesAndFiles() {
        let id = file.id.uuidString
        #expect(AttachmentReference.markdown(for: file, asImage: false) == "[Hesabat son.pdf](deskmate:\(id))")
        #expect(AttachmentReference.markdown(for: file, asImage: true) == "![Hesabat son.pdf](deskmate:\(id))")
    }

    @Test func targetsAndIDs() {
        #expect(AttachmentReference.id(fromTarget: "deskmate:\(file.id.uuidString)") == file.id)
        #expect(AttachmentReference.id(fromTarget: "https://example.com") == nil)
        #expect(AttachmentReference.id(fromTarget: "deskmate:yox") == nil)
        let other = UUID()
        let text = "a ![x](deskmate:\(file.id.uuidString)) b\n[y](DESKMATE:\(other.uuidString)) [z](deskmate:broken)"
        #expect(AttachmentReference.ids(in: text) == [file.id, other])
    }

    /// Plan 018: the files that go along with a mail — in reading order, each once, no images.
    @Test func filesAreListedWithoutImages() {
        let other = UUID()
        let image = UUID()
        let text = "[b.pdf](deskmate:\(other.uuidString)) ![a.png](deskmate:\(image.uuidString))\n[Plan.pdf](deskmate:\(file.id.uuidString)) [yenə](deskmate:\(other.uuidString)) [sayt](https://x.az)"
        #expect(AttachmentReference.files(in: text) == [.init(name: "b.pdf", id: other), .init(name: "Plan.pdf", id: file.id)])
    }

    @Test func namesInPlaceOfLinksForPrintAndMail() {
        let text = "Bax: ![Şəkil.png](deskmate:\(file.id.uuidString)) və [x.pdf](deskmate:\(UUID().uuidString)); [sayt](https://x.az)"
        #expect(AttachmentReference.replacingWithNames(in: text) == "Bax: Şəkil.png və x.pdf; [sayt](https://x.az)")
    }
}
