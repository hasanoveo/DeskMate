import AI
import Foundation
import Testing
@testable import Agent

/// Plan 010, step 7: each model keeps its own check; an unchecked model only reads.
@Suite struct ModelCheckRecordsTests {
    let modelA = AIConfiguration(serverAddress: "http://localhost:8080", model: "sample-model-a")
    let modelB = AIConfiguration(serverAddress: "http://localhost:8080", model: "sample-model-b")
    let otherServer = AIConfiguration(serverAddress: "http://localhost:9090", model: "sample-model-a")
    let notSetUp = AIConfiguration(serverAddress: "", model: "")

    func result(_ capability: AgentCapability, failed: [ModelCheckScenario] = [], day: Double = 0) -> ModelCheckResult {
        ModelCheckResult(capability: capability, failed: failed, total: 10, date: Date(timeIntervalSince1970: 1_800_000_000 + day * 86_400))
    }

    @Test func anUncheckedModelOnlyReads() {
        let records = ModelCheckRecords()
        #expect(records.capability(for: modelA) == .readOnly)
        #expect(records.capability(for: notSetUp) == .readOnly)
        #expect(records.record(for: modelA) == nil)
    }

    @Test func aResultBelongsToItsServerAndModel() {
        var records = ModelCheckRecords()
        records.save(result(.full), for: modelA)
        #expect(records.capability(for: modelA) == .full)
        #expect(records.capability(for: modelB) == .readOnly)
        #expect(records.capability(for: otherServer) == .readOnly)
        // The address is compared as the app reads it: a trailing slash or "/v1" is the same server.
        #expect(records.capability(for: AIConfiguration(serverAddress: "http://localhost:8080/v1/", model: "sample-model-a")) == .full)
        records.save(result(.chatOnly), for: modelB)
        #expect(records.capability(for: modelB) == .chatOnly)
        #expect(records.capability(for: modelA) == .full) // switching back finds the old result
        records.save(result(.full), for: notSetUp) // nothing to keep it for
        #expect(records.record(for: notSetUp) == nil)
    }

    @Test func neitherTheAddressNorTheModelIsStored() throws {
        var records = ModelCheckRecords()
        records.save(result(.readOnly, failed: [.asksWhenAmbiguous]), for: modelA)
        let json = records.json
        #expect(!json.contains("localhost"))
        #expect(!json.contains("sample-model"))
        let reread = ModelCheckRecords(json: json)
        #expect(reread == records)
        #expect(reread.record(for: modelA)?.result.failed == [.asksWhenAmbiguous])
        #expect(ModelCheckRecords(json: "not json") == ModelCheckRecords())
        #expect(ModelCheckRecords().json == "")
    }

    @Test func allowingWritesAnywayIsOnlyForReadOnlyAndEndsWithANewCheck() {
        var records = ModelCheckRecords()
        records.save(result(.readOnly, failed: [.movesADeadline]), for: modelA)
        records.allowWritesAnyway(true, for: modelA)
        #expect(records.capability(for: modelA) == .full)
        #expect(records.capability(for: modelB) == .readOnly) // another model does not get it
        records.allowWritesAnyway(false, for: modelA)
        #expect(records.capability(for: modelA) == .readOnly)

        records.allowWritesAnyway(true, for: modelA)
        records.save(result(.readOnly, failed: [.movesADeadline]), for: modelA)
        #expect(records.capability(for: modelA) == .readOnly)

        records.save(result(.chatOnly), for: modelB)
        records.allowWritesAnyway(true, for: modelB)
        #expect(records.capability(for: modelB) == .chatOnly)
    }

    @Test func onlyTheLatestModelsAreKept() {
        var records = ModelCheckRecords()
        for index in 0..<12 {
            records.save(result(.full, day: Double(index)), for: AIConfiguration(serverAddress: "http://localhost:8080", model: "m\(index)"))
        }
        #expect(records.record(for: AIConfiguration(serverAddress: "http://localhost:8080", model: "m0")) == nil)
        #expect(records.record(for: AIConfiguration(serverAddress: "http://localhost:8080", model: "m1")) == nil)
        #expect(records.record(for: AIConfiguration(serverAddress: "http://localhost:8080", model: "m11")) != nil)
    }
}
