import Foundation
import CoompanionAI

func runOllamaPlannerTests(_ t: TestRunner) {
    t.test("parsePlan_decodesValidOllamaResponse") {
        // Ollama wraps the JSON plan inside message.content as a string
        let contentJSON = #"{"plan":[{"offset_s":0,"action":"walk"},{"offset_s":30,"action":"sit","bubble":"Standup in 5!","sound":"meow"}],"reasoning":"test"}"#
        let escaped = contentJSON.replacingOccurrences(of: "\\", with: "\\\\")
                                 .replacingOccurrences(of: "\"", with: "\\\"")
        let raw = "{\"message\":{\"role\":\"assistant\",\"content\":\"\(escaped)\"}}".data(using: .utf8)!

        guard let plan = try? OllamaPlanner.parsePlan(from: raw) else {
            t.expect(false, "parsePlan returned nil for valid response"); return
        }
        t.expectEqual(plan.steps.count, 2)
        t.expectEqual(plan.steps[0].action, "walk")
        t.expectEqual(plan.steps[1].bubble, "Standup in 5!")
        t.expectEqual(plan.steps[1].sound, "meow")
    }

    t.test("parsePlan_returnsNilForGarbage") {
        let bad = "not json at all".data(using: .utf8)!
        let plan = try? OllamaPlanner.parsePlan(from: bad)
        t.expect(plan == nil, "expected nil for malformed data")
    }

    t.test("parsePlan_clampsPlanTo130sMax") {
        let contentJSON = #"{"plan":[{"offset_s":0,"action":"idle"},{"offset_s":200,"action":"walk"},{"offset_s":90,"action":"sit"}]}"#
        let escaped = contentJSON.replacingOccurrences(of: "\\", with: "\\\\")
                                 .replacingOccurrences(of: "\"", with: "\\\"")
        let raw = "{\"message\":{\"role\":\"assistant\",\"content\":\"\(escaped)\"}}".data(using: .utf8)!

        guard let plan = try? OllamaPlanner.parsePlan(from: raw) else {
            t.expect(false, "parsePlan returned nil"); return
        }
        t.expect(plan.steps.allSatisfy { $0.offsetSeconds <= 130 },
                 "steps exceed 130s cap: \(plan.steps.map { $0.offsetSeconds })")
        t.expectEqual(plan.steps.count, 2) // offset=200 dropped
    }

    t.test("parsePlan_returnsNilWhenContentIsNotJSON") {
        let contentEscaped = "Sure, here is a plan for you"
        let raw = "{\"message\":{\"role\":\"assistant\",\"content\":\"\(contentEscaped)\"}}".data(using: .utf8)!
        let plan = try? OllamaPlanner.parsePlan(from: raw)
        t.expect(plan == nil, "expected nil when content is plain text, not JSON")
    }
}
