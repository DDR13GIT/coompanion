import Foundation
import OSLog

public struct LangfuseGenerationLog: Sendable {
    public let traceId: String
    public let generationId: String
    public let name: String
    public let startedAt: Date
    public let endedAt: Date
    public let model: String
    public let endpoint: String
    public let trigger: MiniContext.Trigger
    public let state: String
    public let input: AnySendable
    public let output: AnySendable
    public let metadata: AnySendable

    public init(
        traceId: String,
        generationId: String,
        name: String,
        startedAt: Date,
        endedAt: Date,
        model: String,
        endpoint: String,
        trigger: MiniContext.Trigger,
        state: String,
        input: AnySendable,
        output: AnySendable,
        metadata: AnySendable
    ) {
        self.traceId = traceId
        self.generationId = generationId
        self.name = name
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.model = model
        self.endpoint = endpoint
        self.trigger = trigger
        self.state = state
        self.input = input
        self.output = output
        self.metadata = metadata
    }
}

/// Type-erased JSON-compatible payload container used to cross actor boundaries.
public struct AnySendable: @unchecked Sendable {
    public let value: Any

    public init(_ value: Any) {
        self.value = value
    }
}

public final class LangfuseClient: Sendable {
    private let config: LangfuseConfig
    private let logger = Logger(subsystem: "com.mini.coompanion", category: "Langfuse")

    public init(config: LangfuseConfig) {
        self.config = config
        logger.info("Langfuse config — enabled: \(config.enabled, privacy: .public), usable: \(config.isUsable, privacy: .public), host: \(config.host, privacy: .public), publicKeyPresent: \(!config.publicKey.isEmpty, privacy: .public), secretKeyPresent: \(!config.secretKey.isEmpty, privacy: .public), environment: \(config.environment, privacy: .public)")
    }

    public func capture(_ log: LangfuseGenerationLog) {
        guard config.isUsable else {
            logger.warning("Langfuse capture skipped — config is not usable")
            return
        }
        logger.info("Langfuse capture queued — traceId: \(log.traceId, privacy: .public), generationId: \(log.generationId, privacy: .public), name: \(log.name, privacy: .public)")
        Task.detached(priority: .utility) { [config, logger] in
            do {
                let result = try await Self.post(log, config: config)
                logger.info("Langfuse generation captured — traceId: \(log.traceId, privacy: .public), successes: \(result.successes, privacy: .public), errors: \(result.errors, privacy: .public)")
            } catch {
                logger.error("Langfuse capture failed — \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private static func post(_ log: LangfuseGenerationLog, config: LangfuseConfig) async throws -> IngestionResult {
        guard let baseURL = URL(string: config.host) else { throw URLError(.badURL) }
        guard let url = URL(string: "/api/public/ingestion", relativeTo: baseURL)?.absoluteURL else {
            throw URLError(.badURL)
        }
        let now = Date()
        let input = log.input.value
        let output = log.output.value
        let metadata = log.metadata.value
        var traceBody: [String: Any] = [
            "id": log.traceId,
            "timestamp": iso(log.startedAt),
            "name": log.name,
            "input": input,
            "output": output,
            "metadata": metadata,
            "tags": ["coompanion", "debug", log.trigger.rawValue],
            "environment": config.environment
        ]
        if let release = config.release { traceBody["release"] = release }
        if let userId = config.userId { traceBody["userId"] = userId }
        if let sessionId = config.sessionId { traceBody["sessionId"] = sessionId }

        let batch: [[String: Any]] = [
            [
                "id": UUID().uuidString,
                "type": "trace-create",
                "timestamp": iso(now),
                "body": traceBody
            ],
            [
                "id": UUID().uuidString,
                "type": "generation-create",
                "timestamp": iso(now),
                "body": [
                    "id": log.generationId,
                    "traceId": log.traceId,
                    "name": "ollama.chat",
                    "startTime": iso(log.startedAt),
                    "endTime": iso(log.endedAt),
                    "model": log.model,
                    "modelParameters": [
                        "endpoint": log.endpoint
                    ],
                    "input": input,
                    "output": output,
                    "metadata": metadata,
                    "environment": config.environment,
                    "level": "DEFAULT"
                ]
            ]
        ]
        let payload: [String: Any] = [
            "batch": batch,
            "metadata": [
                "sdk": "coompanion-swift",
                "debug": true
            ]
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)

        var request = URLRequest(url: url, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Basic \(basicAuth(publicKey: config.publicKey, secretKey: config.secretKey))", forHTTPHeaderField: "Authorization")
        request.httpBody = data

        let (responseData, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? -1
        guard (200...299).contains(status) else {
            let body = String(data: responseData, encoding: .utf8) ?? "<unreadable>"
            throw LangfuseError.http(status: status, body: body)
        }
        let result = try parseIngestionResult(responseData)
        if result.errors > 0 {
            throw LangfuseError.ingestionErrors(result.body)
        }
        return result
    }

    private static func parseIngestionResult(_ data: Data) throws -> IngestionResult {
        let body = String(data: data, encoding: .utf8) ?? "<unreadable>"
        guard !data.isEmpty else {
            return IngestionResult(successes: 0, errors: 0, body: "")
        }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return IngestionResult(successes: 0, errors: 0, body: body)
        }
        let successes = (json["successes"] as? [Any])?.count ?? 0
        let errors = (json["errors"] as? [Any])?.count ?? 0
        return IngestionResult(successes: successes, errors: errors, body: body)
    }

    private static func iso(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }

    private static func basicAuth(publicKey: String, secretKey: String) -> String {
        Data("\(publicKey):\(secretKey)".utf8).base64EncodedString()
    }
}

private enum LangfuseError: LocalizedError {
    case http(status: Int, body: String)
    case ingestionErrors(String)

    var errorDescription: String? {
        switch self {
        case .http(let status, let body):
            return "HTTP \(status): \(body)"
        case .ingestionErrors(let body):
            return "Ingestion errors: \(body)"
        }
    }
}

private struct IngestionResult: Sendable {
    let successes: Int
    let errors: Int
    let body: String
}
