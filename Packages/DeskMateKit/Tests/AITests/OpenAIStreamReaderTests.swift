import Foundation
import Testing
@testable import AI

@Suite struct OpenAIStreamReaderTests {
    /// One event line for a piece of answer text.
    static func event(_ text: String) -> String {
        let json = String(decoding: try! JSONEncoder().encode(text), as: UTF8.self)
        return #"data: {"id":"x","choices":[{"index":0,"delta":{"content":\#(json)}}]}"# + "\n\n"
    }

    /// Reads the blocks one after another and returns the text, or the error the answer ended with.
    func read(_ blocks: [String]) -> Result<String, AIError> {
        var reader = OpenAIStreamReader()
        var text = ""
        do {
            for block in blocks {
                text += try reader.consume(Data(block.utf8)).joined()
            }
            text += try reader.finish() ?? ""
            return .success(text)
        } catch {
            return .failure(AIError(error))
        }
    }

    @Test func piecesArriveInOrder() {
        let stream = Self.event("Görüş") + Self.event(" sabah") + Self.event(" saat üçdədir.") + "data: [DONE]\n\n"
        #expect(read([stream]) == .success("Görüş sabah saat üçdədir."))
    }

    @Test func eachCompletedLineGivesItsPieceAtOnce() throws {
        var reader = OpenAIStreamReader()
        #expect(try reader.consume(Data(Self.event("Bir").utf8)) == ["Bir"])
        #expect(try reader.consume(Data(Self.event(" iki").utf8)) == [" iki"])
        #expect(!reader.isDone)
        #expect(try reader.consume(Data("data: [DONE]\n".utf8)) == [])
        #expect(reader.isDone)
    }

    @Test func aLineSplitAcrossBlocksIsJoined() {
        let line = Self.event("Əlaqə üçün zəng et")
        for cut in [1, 6, line.utf8.count / 2, line.utf8.count - 3] {
            let bytes = Array(line.utf8)
            let first = String(decoding: bytes[..<cut], as: UTF8.self)
            let second = String(decoding: bytes[cut...], as: UTF8.self)
            #expect(read([first, second, "data: [DONE]\n\n"]) == .success("Əlaqə üçün zəng et"))
        }
    }

    @Test func aLetterSplitAcrossBlocksIsNotBroken() throws {
        // "ə" is two bytes: the cut falls between them.
        let bytes = Array(Self.event("ə").utf8)
        let cut = try #require(bytes.firstIndex(of: 0xC9)) + 1
        var reader = OpenAIStreamReader()
        var text = try reader.consume(Data(bytes[..<cut])).joined()
        text += try reader.consume(Data(bytes[cut...])).joined()
        #expect(text == "ə")
    }

    @Test func lettersEmojiNewlinesAndMarkdownSurvive() {
        let text = "## Plan\n\n- **Əsas** iş: _ğüşıöç_ İ I 🙂\n- `kod`"
        #expect(read([Self.event(text), "data: [DONE]\n\n"]) == .success(text))
    }

    @Test func emptyLinesCommentsAndOtherFieldsAreSkipped() {
        let stream = ": keep-alive\n\nevent: message\nid: 7\nretry: 100\n" + Self.event("Salam") + "\r\n\n"
            + "data:{\"choices\":[{\"delta\":{\"content\":\"!\"}}]}\r\n" + "data: [DONE]\r\n"
        #expect(read([stream]) == .success("Salam!"))
    }

    @Test func piecesWithoutTextAreSkipped() {
        let stream = #"data: {"choices":[{"delta":{"role":"assistant"}}]}"# + "\n"
            + #"data: {"choices":[{"delta":{"content":null}}]}"# + "\n"
            + #"data: {"choices":[]}"# + "\n"
            + "data: not json\n"
            + Self.event("Hazırdır")
            + #"data: {"choices":[{"delta":{},"finish_reason":"stop"}]}"# + "\n"
        #expect(read([stream]) == .success("Hazırdır"))
    }

    @Test func nothingIsReadAfterDone() {
        #expect(read([Self.event("Bir"), "data: [DONE]\n", Self.event(" artıq")]) == .success("Bir"))
    }

    @Test func aStreamWithoutDoneOrFinalNewlineStillEnds() {
        let last = String(Self.event(" iki").dropLast(2))
        #expect(read([Self.event("Bir"), last]) == .success("Bir iki"))
    }

    @Test func thinkingSentAsSeparateFieldIsDropped() {
        let stream = #"data: {"choices":[{"delta":{"reasoning_content":"İstifadəçi qısa cavab istəyir"}}]}"# + "\n"
            + #"data: {"choices":[{"delta":{"reasoning":"daha bir fikir","content":""}}]}"# + "\n"
            + Self.event("Cavab")
        #expect(read([stream]) == .success("Cavab"))
    }

    @Test func thinkingIsReportedOnceAndOnlyBeforeTheAnswer() throws {
        /// Reads the blocks one by one; after each, whether thinking was reported.
        func reports(_ blocks: [String]) throws -> [Bool] {
            var reader = OpenAIStreamReader()
            var reported = [reader.takeThinking()]
            for block in blocks {
                _ = try reader.consume(Data(block.utf8))
                reported.append(reader.takeThinking())
            }
            return reported
        }
        let reasoning = #"data: {"choices":[{"delta":{"reasoning_content":"fikir"}}]}"# + "\n"
        #expect(try reports([reasoning, reasoning, Self.event("Cavab")]) == [false, true, false, false])
        // The other name of the same field.
        let other = #"data: {"choices":[{"delta":{"reasoning":"fikir","content":""}}]}"# + "\n"
        #expect(try reports([other]) == [false, true])
        // Thinking written inside the text counts too.
        #expect(try reports([Self.event("<think>fikir"), Self.event(" davam</think>Cavab")]) == [false, true, false])
        // An answer that starts with text never reports thinking.
        #expect(try reports([Self.event("Cavab"), reasoning]) == [false, false, false])
    }

    @Test func thinkingInsideTheTextIsDropped() {
        #expect(read([Self.event("<think>Əvvəlcə düşünürəm.</think>\n\nCavab")]) == .success("\n\nCavab"))
        // The tags and the thinking arrive in small pieces.
        let pieces = ["<th", "ink>fikir", " davam edir</th", "ink>", "Cav", "ab"]
        #expect(read(pieces.map(Self.event)) == .success("Cavab"))
    }

    @Test func aTagAfterTheAnswerStartedIsText() {
        let text = "Teqi belə yaz: <think>nümunə</think> və davam et."
        #expect(read([Self.event(text)]) == .success(text))
        #expect(read([Self.event("a < b"), Self.event(" və <t"), Self.event("b>")]) == .success("a < b və <tb>"))
    }

    @Test func textThatOnlyLooksLikeATagIsKept() {
        #expect(read([Self.event("<th"), Self.event("ead>Cədvəl")]) == .success("<thead>Cədvəl"))
        #expect(read([Self.event("<thin")]) == .success("<thin"))
    }

    @Test func anAnswerWithoutTextIsAnEmptyAnswer() {
        #expect(read(["data: [DONE]\n\n"]) == .failure(.emptyResponse))
        #expect(read([]) == .failure(.emptyResponse))
        #expect(read([Self.event("<think>yalnız düşünmə</think>"), "data: [DONE]\n"]) == .failure(.emptyResponse))
        #expect(read([Self.event("  \n"), "data: [DONE]\n"]) == .failure(.emptyResponse))
        #expect(read([Self.event("<think>bitməyən düşünmə")]) == .failure(.emptyResponse))
    }

    @Test func anErrorInsideTheStreamEndsIt() {
        let unknownModel = #"data: {"error":{"message":"model not found","code":"model_not_found"}}"# + "\n"
        #expect(read([unknownModel]) == .failure(.modelNotFound))
        let overloaded = #"data: {"error":{"message":"server overloaded","code":503}}"# + "\n"
        #expect(read([Self.event("Bir"), overloaded]) == .failure(.server(status: nil)))
    }

    @Test func aServerThatDidNotStreamIsStillRead() {
        let whole = #"{"id":"x","choices":[{"index":0,"message":{"role":"assistant","content":"<think>fikir</think>Bütöv cavab"}}]}"#
        #expect(read([whole]) == .success("Bütöv cavab"))
        let pretty = "{\n  \"choices\": [\n    {\"message\": {\"content\": \"İki sətirli\\ncavab\"}}\n  ]\n}\n"
        #expect(read([pretty]) == .success("İki sətirli\ncavab"))
        #expect(read([#"{"error":{"message":"Incorrect API key provided","code":"invalid_api_key"}}"#]) == .failure(.unauthorized))
        #expect(read(["<html>gateway</html>"]) == .failure(.emptyResponse))
    }
}
