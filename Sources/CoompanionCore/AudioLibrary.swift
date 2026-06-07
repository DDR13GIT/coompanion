import Foundation

public struct AudioLibrary {
    private let clips: [SoundCategory: [URL]]
    public init(clips: [SoundCategory: [URL]]) { self.clips = clips }

    public func pick(_ category: SoundCategory,
                     using rng: inout any RandomNumberGenerator) -> URL? {
        guard let list = clips[category], !list.isEmpty else { return nil }
        let idx = Int.random(in: 0..<list.count, using: &rng)
        return list[idx]
    }

    private static let audioExtensions: Set<String> = ["wav", "m4a", "aiff", "caf", "mp3"]

    /// Scan `<root>/<category>/` folders for audio files.
    public static func scan(
        root: URL,
        contents: (URL) -> [URL] = {
            (try? FileManager.default.contentsOfDirectory(
                at: $0, includingPropertiesForKeys: nil)) ?? []
        }
    ) -> AudioLibrary {
        var map: [SoundCategory: [URL]] = [:]
        for cat in SoundCategory.allCases {
            let dir = root.appendingPathComponent(cat.rawValue)
            let files = contents(dir)
                .filter { audioExtensions.contains($0.pathExtension.lowercased()) }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
            if !files.isEmpty { map[cat] = files }
        }
        return AudioLibrary(clips: map)
    }
}
