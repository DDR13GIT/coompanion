import Foundation

public struct AnimationManifest: Codable, Equatable, Sendable {
    public struct StateAnim: Codable, Equatable, Sendable {
        public let frames: [Int]
        public let fps: Double
        public let loop: Bool
    }
    public let frameSize: [Int]            // [width, height]
    public let states: [String: StateAnim]
}

public enum AnimationLibraryError: Error, Equatable {
    case notFound
}

public struct AnimationLibrary {
    public let manifest: AnimationManifest
    public init(manifest: AnimationManifest) { self.manifest = manifest }

    /// Try the user override folder first, then the bundled default.
    public static func loadManifest(
        userURL: URL?,
        bundledURL: URL,
        fileExists: (URL) -> Bool = { FileManager.default.fileExists(atPath: $0.path) },
        readData: (URL) throws -> Data = { try Data(contentsOf: $0) }
    ) throws -> AnimationManifest {
        for url in [userURL, bundledURL].compactMap({ $0 }) where fileExists(url) {
            if let data = try? readData(url),
               let m = try? JSONDecoder().decode(AnimationManifest.self, from: data) {
                return m
            }
        }
        throw AnimationLibraryError.notFound
    }

    public func anim(for state: PetState) -> AnimationManifest.StateAnim? {
        manifest.states[state.rawValue]
    }
}
