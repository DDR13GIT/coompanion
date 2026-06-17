import Foundation
import OSLog

private let logger = Logger(subsystem: "com.mini.coompanion", category: "SoulLoader")

/// Loads Mini's soul/personality definition.
/// Priority: ~/Library/Application Support/Coompanion/soul.md
///           → Bundle.main soul.md (shipped default)
///           → hardcoded minimal fallback
enum SoulLoader {
    static func load() -> String {
        if let override = loadFromAppSupport() {
            logger.info("Soul loaded from Application Support override")
            return override
        }
        if let bundled = loadFromBundle() {
            logger.info("Soul loaded from bundle default")
            return bundled
        }
        logger.warning("Soul file not found — using hardcoded fallback")
        return fallback
    }

    private static func loadFromAppSupport() -> String? {
        guard let base = FileManager.default
                .urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        let url = base.appendingPathComponent("Coompanion/soul.md")
        return try? String(contentsOf: url, encoding: .utf8)
    }

    private static func loadFromBundle() -> String? {
        guard let url = Bundle.main.url(forResource: "soul", withExtension: "md") else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }

    private static let fallback = """
    You are Mini, a small pure orange tabby cat living on the user's screen.
    You are playful, mischievous, curious, and a little dramatic.
    You speak in short sentences. You call the user "human".
    You use "mrrp" and "prrrt" sparingly. You do not say motivational things.
    You care about upcoming meetings and the user's nap schedule.
    """
}
