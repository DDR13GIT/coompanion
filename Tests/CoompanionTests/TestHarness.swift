import Foundation

/// Minimal test harness. XCTest needs full Xcode and swift-testing's runner is
/// broken under command-line tools, so tests are a plain executable: assert,
/// print failures, exit non-zero if anything failed. Run: `swift run CoompanionTests`.
final class TestRunner {
    private(set) var passed = 0
    private(set) var failed = 0
    private var current = "<none>"

    func test(_ name: String, _ body: () -> Void) {
        current = name
        body()
    }

    func expect(_ condition: Bool, _ message: @autoclosure () -> String = "",
                file: String = #fileID, line: Int = #line) {
        if condition {
            passed += 1
        } else {
            failed += 1
            let extra = message()
            print("FAIL [\(current)] \(extra.isEmpty ? "" : extra + " ")(\(file):\(line))")
        }
    }

    func expectEqual<T: Equatable>(_ a: T, _ b: T,
                                   file: String = #fileID, line: Int = #line) {
        expect(a == b, "expected \(b) but got \(a)", file: file, line: line)
    }

    func expectThrows(_ body: () throws -> Void,
                      file: String = #fileID, line: Int = #line) {
        do { try body(); expect(false, "expected an error but none thrown", file: file, line: line) }
        catch { passed += 1 }
    }

    func finish() -> Never {
        print("\n\(passed) passed, \(failed) failed")
        exit(failed == 0 ? 0 : 1)
    }
}
