import CoompanionCore
import Foundation

private let sampleManifestJSON = """
{ "frameSize": [64,64], "states": { "idle": {"frames":[0,1,2,1],"fps":4,"loop":true}, "walk": {"frames":[8,9,10,11],"fps":8,"loop":true} } }
""".data(using: .utf8)!

func runAnimationManifestTests(_ t: TestRunner) {
    t.test("decodesManifest") {
        let m = try! JSONDecoder().decode(AnimationManifest.self, from: sampleManifestJSON)
        t.expectEqual(m.frameSize, [64,64])
        t.expectEqual(m.states["idle"]?.frames ?? [], [0,1,2,1])
        t.expectEqual(m.states["walk"]?.fps ?? 0, 8)
    }
    t.test("loaderPrefersUserFolder") {
        let userURL = URL(fileURLWithPath: "/user/manifest.json")
        let bundledURL = URL(fileURLWithPath: "/bundled/manifest.json")
        let m = try! AnimationLibrary.loadManifest(userURL: userURL, bundledURL: bundledURL,
                    fileExists: { $0 == userURL }, readData: { _ in sampleManifestJSON })
        t.expect(m.states["idle"] != nil)
    }
    t.test("loaderFallsBackToBundled") {
        let userURL = URL(fileURLWithPath: "/user/manifest.json")
        let bundledURL = URL(fileURLWithPath: "/bundled/manifest.json")
        var readURLs: [URL] = []
        _ = try! AnimationLibrary.loadManifest(userURL: userURL, bundledURL: bundledURL,
                    fileExists: { $0 == bundledURL }, readData: { readURLs.append($0); return sampleManifestJSON })
        t.expectEqual(readURLs, [bundledURL])
    }
    t.test("loaderThrowsWhenNonePresent") {
        let bundledURL = URL(fileURLWithPath: "/bundled/manifest.json")
        t.expectThrows {
            _ = try AnimationLibrary.loadManifest(userURL: nil, bundledURL: bundledURL,
                    fileExists: { _ in false }, readData: { _ in Data() })
        }
    }
}
