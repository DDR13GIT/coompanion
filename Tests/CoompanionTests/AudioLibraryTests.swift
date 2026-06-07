import CoompanionCore
import Foundation

func runAudioLibraryTests(_ t: TestRunner) {
    t.test("pickReturnsNilForEmptyCategory") {
        let lib = AudioLibrary(clips: [:])
        var g: any RandomNumberGenerator = SeededGenerator(seed: 1)
        t.expect(lib.pick(.meow, using: &g) == nil)
    }
    t.test("pickReturnsAClipFromCategory") {
        let urls = [URL(fileURLWithPath: "/a/meow1.wav"), URL(fileURLWithPath: "/a/meow2.wav")]
        let lib = AudioLibrary(clips: [.meow: urls])
        var g: any RandomNumberGenerator = SeededGenerator(seed: 1)
        let picked = lib.pick(.meow, using: &g)
        t.expect(picked != nil)
        t.expect(urls.contains(picked!))
    }
    t.test("scanGroupsAudioFilesByCategoryFolder") {
        let root = URL(fileURLWithPath: "/root")
        let lib = AudioLibrary.scan(root: root) { dir in
            if dir.lastPathComponent == "meow" {
                return [root.appendingPathComponent("meow/m1.wav"),
                        root.appendingPathComponent("meow/notes.txt")]
            }
            return []
        }
        var g: any RandomNumberGenerator = SeededGenerator(seed: 1)
        t.expectEqual(lib.pick(.meow, using: &g)?.lastPathComponent ?? "", "m1.wav")
        t.expect(lib.pick(.purr, using: &g) == nil)
    }
}
