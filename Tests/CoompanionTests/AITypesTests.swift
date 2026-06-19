import Foundation
import CoompanionAI

func runAITypesTests(_ t: TestRunner) {
    t.test("MiniContext_encodesToSnakeCaseKeys") {
        let ctx = MiniContext(
            currentTime: "2026-06-17T20:00:00+06:00",
            userIdleSeconds: 10,
            nextEvents: [.init(title: "Standup", startsInMinutes: 12, durationMinutes: 30)],
            activeReminders: ["Buy groceries"],
            recentNotesCount: 2,
            currentMiniState: "idle",
            trigger: .heartbeat
        )
        guard let data = try? JSONEncoder.mini.encode(ctx),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            t.expect(false, "encode failed"); return
        }
        t.expect(dict["current_time"] != nil, "missing current_time")
        t.expect(dict["user_idle_seconds"] != nil, "missing user_idle_seconds")
        t.expect(dict["next_events"] != nil, "missing next_events")
        t.expect(dict["active_reminders"] != nil, "missing active_reminders")
        t.expect(dict["recent_notes_count"] != nil, "missing recent_notes_count")
        t.expect(dict["current_mini_state"] != nil, "missing current_mini_state")
        t.expect(dict["trigger"] != nil, "missing trigger")
    }

    t.test("MiniContext_urgentEventTriggerEncodesCorrectly") {
        let ctx = MiniContext(
            currentTime: "", userIdleSeconds: 0, nextEvents: [],
            activeReminders: [], recentNotesCount: 0,
            currentMiniState: "idle", trigger: .urgentEvent
        )
        guard let data = try? JSONEncoder.mini.encode(ctx),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let trigger = dict["trigger"] as? String else {
            t.expect(false, "encode failed"); return
        }
        t.expectEqual(trigger, "urgent_event")
    }

    t.test("BehaviorPlan_decodesFromValidJSON") {
        let json = """
        {
          "plan": [
            {"offset_s": 0, "action": "walk"},
            {"offset_s": 30, "action": "sit", "bubble": "Meeting soon!", "sound": "meow"}
          ],
          "reasoning": "test"
        }
        """.data(using: .utf8)!
        guard let plan = try? JSONDecoder.mini.decode(BehaviorPlan.self, from: json) else {
            t.expect(false, "decode failed"); return
        }
        t.expectEqual(plan.steps.count, 2)
        t.expectEqual(plan.steps[0].action, "walk")
        t.expectEqual(plan.steps[0].offsetSeconds, 0)
        t.expectEqual(plan.steps[1].bubble, "Meeting soon!")
        t.expectEqual(plan.steps[1].sound, "meow")
        t.expectEqual(plan.reasoning, "test")
    }

    t.test("BehaviorPlan_optionalFieldsDefaultToNil") {
        let json = #"{"plan":[{"offset_s":5,"action":"groom"}]}"#.data(using: .utf8)!
        guard let plan = try? JSONDecoder.mini.decode(BehaviorPlan.self, from: json) else {
            t.expect(false, "decode failed"); return
        }
        t.expect(plan.steps[0].bubble == nil, "expected nil bubble")
        t.expect(plan.steps[0].sound == nil, "expected nil sound")
        t.expect(plan.reasoning == nil, "expected nil reasoning")
    }

    t.test("CalendarEvent_encodesToSnakeCaseKeys") {
        let event = MiniContext.CalendarEvent(title: "Lunch", startsInMinutes: 60, durationMinutes: 30)
        guard let data = try? JSONEncoder.mini.encode(event),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            t.expect(false, "encode failed"); return
        }
        t.expect(dict["starts_in_minutes"] != nil, "missing starts_in_minutes")
        t.expect(dict["duration_minutes"] != nil, "missing duration_minutes")
    }

    t.test("OllamaConfig_langfuseDefaultsToDisabled") {
        let json = #"{"model":"mini-test"}"#.data(using: .utf8)!
        guard let config = try? JSONDecoder.mini.decode(OllamaConfig.self, from: json) else {
            t.expect(false, "decode failed"); return
        }
        t.expectEqual(config.model, "mini-test")
        t.expect(!config.langfuse.enabled, "expected langfuse disabled by default")
        t.expect(!config.langfuse.isUsable, "expected langfuse unusable without keys")
    }

    t.test("OllamaConfig_decodesLangfuseBlock") {
        let json = """
        {
          "langfuse": {
            "enabled": true,
            "host": "https://us.cloud.langfuse.com",
            "public_key": "pk-lf-test",
            "secret_key": "sk-lf-test",
            "environment": "debug",
            "user_id": "local-debug",
            "session_id": "session-1"
          }
        }
        """.data(using: .utf8)!
        guard let config = try? JSONDecoder.mini.decode(OllamaConfig.self, from: json) else {
            t.expect(false, "decode failed"); return
        }
        t.expect(config.langfuse.enabled, "expected langfuse enabled")
        t.expect(config.langfuse.isUsable, "expected langfuse usable with keys")
        t.expectEqual(config.langfuse.host, "https://us.cloud.langfuse.com")
        t.expectEqual(config.langfuse.userId, "local-debug")
        t.expectEqual(config.langfuse.sessionId, "session-1")
    }
}
