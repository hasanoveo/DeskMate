import Foundation
import Testing
@testable import AI

@MainActor
@Suite struct TextEditRunTests {
    typealias Phase = TextEditRun.Phase

    /// A run over `provider` that records every phase it goes through.
    func makeRun(_ provider: FakeAIProvider) -> (run: TextEditRun, phases: () -> [Phase]) {
        final class Log { var phases: [Phase] = [] }
        let log = Log()
        let run = TextEditRun { provider }
        run.onPhaseChange = { log.phases.append($0) }
        return (run, { log.phases })
    }

    @Test func theAnswerArrivesPieceByPieceAndBecomesAProposal() async {
        let provider = FakeAIProvider(.text("Yeni"), .text(" mətn"), .text(" hazırdır."))
        let (run, phases) = makeRun(provider)
        #expect(run.phase == .choosing)

        run.start(.fix, on: "Köhnə mətn hazırdı")
        await run.settle()

        #expect(phases() == [
            .running(action: .fix, text: ""),
            .running(action: .fix, text: "Yeni"),
            .running(action: .fix, text: "Yeni mətn"),
            .running(action: .fix, text: "Yeni mətn hazırdır."),
            .ready(action: .fix, proposal: "Yeni mətn hazırdır."),
        ])
        #expect(provider.requests == [TextEditPrompt.request(for: .fix, text: "Köhnə mətn hazırdı")])
    }

    @Test func theProposalIsCleanedAndKeepsTheBlankSpaceAroundTheText() async {
        let provider = FakeAIProvider(.text("<think>Düşünürəm.</think>\n\n"), .text("\"Yeni mətn\"\n"))
        let (run, phases) = makeRun(provider)
        run.start(.improve, on: "  Köhnə mətn\n")
        await run.settle()
        #expect(run.phase == .ready(action: .improve, proposal: "  Yeni mətn\n"))
        // Thinking never shows, not even while it arrives.
        #expect(phases().contains(.running(action: .improve, text: "")))
        #expect(!phases().contains { if case .running(_, let text) = $0 { text.contains("Düşün") } else { false } })
    }

    @Test func thinkingKeepsTheRunWaitingWithoutText() async {
        let provider = FakeAIProvider(.thinking, .text("Yeni mətn"))
        let (run, phases) = makeRun(provider)
        run.start(.fix, on: "Köhnə mətn")
        await run.settle()
        #expect(phases() == [
            .running(action: .fix, text: ""),
            .running(action: .fix, text: "Yeni mətn"),
            .ready(action: .fix, proposal: "Yeni mətn"),
        ])
    }

    @Test func aTitleSuggestionIsOneLine() async {
        let provider = FakeAIProvider(.text("# Rüblük hesabatın planı.\n\nİzah."))
        let (run, _) = makeRun(provider)
        run.start(.suggestTitle, on: "Uzun qeydlər\n\n- bir\n- iki\n")
        await run.settle()
        #expect(run.phase == .ready(action: .suggestTitle, proposal: "Rüblük hesabatın planı"))
    }

    @Test func cancellingStopsTheRequestAndGoesBackToChoosing() async {
        let provider = FakeAIProvider(.text("Yeni"), .hang, .text("heç vaxt"))
        let (run, phases) = makeRun(provider)
        run.start(.shorten, on: "Köhnə mətn")
        while provider.delivered < 1 || run.phase == .running(action: .shorten, text: "") { await Task.yield() }
        #expect(run.phase == .running(action: .shorten, text: "Yeni"))

        run.cancel()
        #expect(run.phase == .choosing)
        while provider.terminations < 1 { await Task.yield() }
        for _ in 0..<50 { await Task.yield() }
        // Nothing arrives after the cancel, and the phase stays where the user left it.
        #expect(provider.delivered == 1)
        #expect(phases().last == .choosing)
        #expect(run.phase == .choosing)
    }

    @Test func tryingAgainDropsTheProposalAndAsksOnceMore() async {
        let provider = FakeAIProvider(scripts: [[.text("Birinci təklif")], [.text("İkinci"), .text(" təklif")]])
        let (run, phases) = makeRun(provider)
        run.start(.improve, on: "Köhnə mətn")
        await run.settle()
        #expect(run.phase == .ready(action: .improve, proposal: "Birinci təklif"))

        run.retry()
        #expect(run.phase == .running(action: .improve, text: ""))
        await run.settle()
        #expect(run.phase == .ready(action: .improve, proposal: "İkinci təklif"))
        #expect(provider.requests.count == 2)
        #expect(provider.requests[0] == provider.requests[1])
        #expect(phases().suffix(4) == [
            .running(action: .improve, text: ""),
            .running(action: .improve, text: "İkinci"),
            .running(action: .improve, text: "İkinci təklif"),
            .ready(action: .improve, proposal: "İkinci təklif"),
        ])
    }

    @Test func tryingAgainWithNothingAskedDoesNothing() {
        let provider = FakeAIProvider(.text("x"))
        let (run, phases) = makeRun(provider)
        run.retry()
        #expect(run.phase == .choosing)
        #expect(phases().isEmpty)
        #expect(provider.requests.isEmpty)
    }

    @Test(arguments: [AIError.unreachable, .unauthorized, .modelNotFound, .timedOut, .server(status: 500)])
    func aFailedRequestIsAFailedPhase(error: AIError) async {
        let provider = FakeAIProvider(.text("Yarımçıq"), .fail(error))
        let (run, _) = makeRun(provider)
        run.start(.expand, on: "Köhnə mətn")
        await run.settle()
        #expect(run.phase == .failed(action: .expand, error: error))

        // Trying again after a failure works.
        run.retry()
        await run.settle()
        #expect(provider.requests.count == 2)
    }

    @Test func anAnswerWithoutTextIsAnEmptyAnswer() async {
        for provider in [FakeAIProvider(), FakeAIProvider(.text("  \n")), FakeAIProvider(.text("<think>yalnız fikir</think>"))] {
            let (run, _) = makeRun(provider)
            run.start(.fix, on: "Köhnə mətn")
            await run.settle()
            #expect(run.phase == .failed(action: .fix, error: .emptyResponse))
        }
    }

    @Test func withoutAConfiguredProviderNothingIsSent() {
        var asked = 0
        let run = TextEditRun { () throws(AIError) -> any AIProvider in
            asked += 1
            throw .notConfigured
        }
        run.start(.translate, on: "Köhnə mətn")
        #expect(run.phase == .failed(action: .translate, error: .notConfigured))
        #expect(asked == 1)

        let denied = TextEditRun { () throws(AIError) -> any AIProvider in throw .keyUnavailable }
        denied.start(.fix, on: "Köhnə mətn")
        #expect(denied.phase == .failed(action: .fix, error: .keyUnavailable))
    }

    @Test func theProviderIsAskedForAtEachStart() async {
        var providers = [FakeAIProvider(.text("köhnə sazlama")), FakeAIProvider(.text("yeni sazlama"))]
        let run = TextEditRun { providers.removeFirst() }
        run.start(.fix, on: "Mətn")
        await run.settle()
        run.retry()
        await run.settle()
        #expect(run.phase == .ready(action: .fix, proposal: "yeni sazlama"))
    }

    @Test func aNewActionReplacesTheRunningOne() async {
        let provider = FakeAIProvider(scripts: [[.text("Birinci"), .hang], [.text("İkinci")]])
        let (run, _) = makeRun(provider)
        run.start(.shorten, on: "Köhnə mətn")
        while provider.delivered < 1 { await Task.yield() }
        run.start(.custom("Daha rəsmi yaz"), on: "Köhnə mətn")
        await run.settle()
        #expect(run.phase == .ready(action: .custom("Daha rəsmi yaz"), proposal: "İkinci"))
        while provider.terminations < 2 { await Task.yield() }
        #expect(provider.requests.count == 2)
    }
}
