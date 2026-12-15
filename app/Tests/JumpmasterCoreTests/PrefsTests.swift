import Foundation
import Testing
@testable import JumpmasterCore

/// Settings by request and in Settings: pointer speed, overlay colours, speed presets.
@Suite struct PrefsTests {
    @Test func speedWordsStepOneLevelAndStopAtTheEnds() {
        #expect(PointerPace.normal.applying("slower") == .slow)
        #expect(PointerPace.slow.applying("slower") == .slow)
        #expect(PointerPace.normal.applying("faster") == .fast)
        #expect(PointerPace.fast.applying("faster") == .fast)
        #expect(PointerPace.fast.applying("normal") == .normal)
        #expect(PointerPace.slow.applying("warp") == nil)
        #expect(PointerPace.slow.factor < PointerPace.normal.factor && PointerPace.normal.factor < PointerPace.fast.factor)
    }

    @Test func requestChangesSpeedAndSaysSo() {
        let r = PrefsRequest.apply(PrefsSet(pointer_speed: "slower"), pace: .normal, colors: nil)
        #expect(r.pace == .slow && r.colors == nil && r.message == "Pointer speed: Slow.")
        let end = PrefsRequest.apply(PrefsSet(pointer_speed: "slower"), pace: .slow, colors: nil)
        #expect(end.pace == .slow && end.message.contains("already Slow"))
    }

    @Test func contrastIsTheWCAGFormula() {
        #expect(abs(OverlayColors.contrast(0xFFFFFF, 0x000000) - 21) < 0.001)
        #expect(abs(OverlayColors.contrast(0x777777, 0xFFFFFF) - 4.48) < 0.01)
        #expect(OverlayColors(text: 0xF7F9FB, background: 0x172630).readable)
    }

    @Test func aReadablePairIsUsedAndAnUnreadableOneRefused() {
        let ok = PrefsRequest.apply(PrefsSet(overlay_text: "#FFFFFF", overlay_background: "#0E326A"), pace: .normal, colors: nil)
        #expect(ok.colors == OverlayColors(text: 0xFFFFFF, background: 0x0E326A))
        #expect(ok.message == "Overlay colours: #FFFFFF text on #0E326A.")
        let before = OverlayColors(text: 0xFFFFFF, background: 0x000000)
        let bad = PrefsRequest.apply(PrefsSet(overlay_text: "#FFD60A", overlay_background: "#FFFFFF"), pace: .normal, colors: before)
        #expect(bad.colors == before)  // nothing changed
        #expect(bad.message.contains("hard to read") && bad.message.contains("4.5:1"))
    }

    @Test func oneColourKeepsTheOtherOnlyWhileReadable() {
        let navy = OverlayColors(text: 0xFFFFFF, background: 0x172630)
        // Yellow on navy is fine: background kept.
        #expect(OverlayColors.resolve(text: 0xFFD60A, background: nil, current: navy)
            == .set(OverlayColors(text: 0xFFD60A, background: 0x172630), adjusted: false))
        // Navy text on the navy background is not: the background becomes white.
        #expect(OverlayColors.resolve(text: 0x172630, background: nil, current: navy)
            == .set(OverlayColors(text: 0x172630, background: 0xFFFFFF), adjusted: true))
        // From the default look, the partner is chosen for the best contrast.
        #expect(OverlayColors.resolve(text: nil, background: 0x000000, current: nil)
            == .set(OverlayColors(text: 0xFFFFFF, background: 0x000000), adjusted: false))
        #expect(OverlayColors.resolve(text: nil, background: nil, current: navy) == nil)
    }

    @Test func everyPairThatCanBeStoredIsReadable() {
        // Whatever one colour the user picks, the result passes AA.
        for hex in stride(from: UInt32(0), through: 0xFFFFFF, by: 0x030507) {
            for current in [nil, OverlayColors(text: 0xFFFFFF, background: 0x172630)] as [OverlayColors?] {
                for asText in [true, false] {
                    guard case .set(let pair, _)? = OverlayColors.resolve(text: asText ? hex : nil, background: asText ? nil : hex,
                                                                           current: current)
                    else { Issue.record("no result for \(OverlayColors.hex(hex))"); return }
                    #expect(pair.readable, "\(pair.stored)")
                }
            }
        }
    }

    @Test func savedColoursRoundTripAndDamagedOnesLoadAsDefault() {
        let pair = OverlayColors(text: 0xFFFFFF, background: 0x0E326A)
        #expect(OverlayColors(stored: pair.stored) == pair)
        #expect(OverlayColors(stored: "#FFFFFF/#FFFFFE") == nil)  // unreadable: never applied
        #expect(OverlayColors(stored: "white on blue") == nil)
        let reset = PrefsRequest.apply(PrefsSet(overlay_reset: true), pace: .fast, colors: pair)
        #expect(reset.colors == nil && reset.pace == .fast)
    }

    private func mapping() -> Mapping { Mapping(shotW: 1000, shotH: 600, display: DisplayGeometry(id: 1, x: 0, y: 0, widthPt: 1000, heightPt: 600, scale: 1)) }

    @Test func normalSpeedPlansExactlyAsBefore() throws {
        var held = HeldState()
        let click = try EventPlanner.plan(.click(x: 10, y: 20, button: .left, count: 1), mapping: mapping(), held: &held, pace: .normal)
        #expect(click.map(\.kind) == [.mouseMove, .mouseDown, .mouseUp])
        let drag = try EventPlanner.plan(.drag(x1: 0, y1: 0, x2: 80, y2: 0), mapping: mapping(), held: &held, pace: .normal)
        #expect(drag.filter { $0.kind == .sleep }.map(\.ms) == [50] + Array(repeating: 12, count: 8))
    }

    @Test func speedOnlyChangesWaitsNeverTheEvents() throws {
        func plan(_ c: Command, _ p: PointerPace) throws -> [OSEvent] {
            var held = HeldState()
            return try EventPlanner.plan(c, mapping: mapping(), held: &held, pace: p)
        }
        func total(_ e: [OSEvent]) -> Int { e.filter { $0.kind == .sleep }.map(\.ms).reduce(0, +) }
        for cmd in [Command.click(x: 10, y: 20, button: .left, count: 2), .drag(x1: 0, y1: 0, x2: 80, y2: 40), .move(x: 5, y: 5)] {
            let slow = try plan(cmd, .slow), normal = try plan(cmd, .normal), fast = try plan(cmd, .fast)
            // Same clicks, moves and positions at every speed.
            #expect(slow.filter { $0.kind != .sleep } == normal.filter { $0.kind != .sleep })
            #expect(fast.filter { $0.kind != .sleep } == normal.filter { $0.kind != .sleep })
            #expect(total(slow) >= total(normal) && total(normal) >= total(fast))
        }
        #expect(total(try plan(.drag(x1: 0, y1: 0, x2: 80, y2: 40), .slow)) > total(try plan(.drag(x1: 0, y1: 0, x2: 80, y2: 40), .fast)))
        #expect(total(try plan(.click(x: 1, y: 1, button: .left, count: 1), .slow)) > 0)  // the pointer settles before the click
    }

    @Test func presetsMatchTheTableTheBrainShips() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("src/jumpmaster/speed_presets.json"))
        let table = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let planners = try #require(table["planners"] as? [String: [String: String]])
        #expect(Set(planners.keys) == Set(SpeedPreset.planners.keys))
        for (vendor, pair) in planners {
            #expect(SpeedPreset.standard.planner(vendor: vendor) == pair["default"])
            #expect(SpeedPreset.fastest.planner(vendor: vendor) == pair["fastest"])
        }
        #expect(table["decider"] as? String == SpeedPreset.decider)
        #expect(table["benchmarked"] as? Bool == SpeedPreset.benchmarked && !SpeedPreset.benchmarked)
    }

    @Test func presetsFollowTheModelAndSayTheyAreNotBenchmarked() {
        #expect(SpeedPreset.current(vendor: "openai", model: "gpt-6-luna") == .fastest)
        #expect(SpeedPreset.current(vendor: "openai", model: "gpt-6.1-terra") == .standard)
        #expect(SpeedPreset.current(vendor: "openai", model: "something-else") == nil)
        #expect(SpeedPreset.current(vendor: "lmstudio", model: "x") == nil)
        for p in BrainLaunch.providers {
            #expect(SpeedPreset.summary(vendor: p.vendor).contains(SpeedPreset.planners[p.vendor] == nil ? "No presets" : "Not benchmarked"))
        }
        // Every app provider's first-run model is one of its presets.
        for p in BrainLaunch.providers where SpeedPreset.planners[p.vendor] != nil {
            #expect(SpeedPreset.current(vendor: p.vendor, model: p.defaultModel) != nil, "\(p.name)")
        }
    }

    @Test func serversYouRunYourselfAreOfferedAndStayLocalByDefault() {
        for name in ["Local", "LM Studio", "vLLM", "OpenAI-compatible"] {
            let p = BrainLaunch.provider(named: name)
            #expect(p.name == name && p.localServer != nil)
            #expect(Disclosure.recipients(provider: name, liveProvider: nil, openAIKey: false, localBaseURL: nil).isEmpty)
            #expect(Disclosure.recipients(provider: name, liveProvider: nil, openAIKey: false, localBaseURL: "http://gpu-box.lan:8000/v1")
                == ["the \(p.localServer!) server at gpu-box.lan"])
        }
        #expect(BrainLaunch.spec(provider: "vLLM", model: "Qwen/Qwen2.5-VL") == "vllm:Qwen/Qwen2.5-VL")
        #expect(Disclosure.baseURL(vendor: "openai-compatible", env: ["JUMPMASTER_OPENAI_COMPATIBLE_BASE_URL": "https://x.example/v1"], configText: nil)
            == "https://x.example/v1")
        #expect(Disclosure.baseURL(vendor: "lmstudio", env: [:], configText: "[base_urls]\nlmstudio = \"http://10.0.0.2:1234/v1\"\n")
            == "http://10.0.0.2:1234/v1")
    }
}
