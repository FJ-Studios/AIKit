import Foundation
import Testing

@Suite("Process launch ratchet")
struct ProcessLaunchRatchetTests {

    /// Bare `Process()` construction allowed in `Sources/`, keyed by repo-relative path,
    /// valued by the count allowed. Shrink-only: an entry the code no longer matches fails
    /// the test, so the list can only get shorter. Every subprocess launch goes through a
    /// ShellKit wrapper (`TimedShellExecutor`, `DetachedProcess` or `InteractiveProcess`),
    /// so the list is empty.
    static let allowance: [String: Int] = [:]

    static let sourcesRoot: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Sources")

    /// Counts bare `Process()` constructions per repo-relative `.swift` path under `root`.
    static func bareProcessCounts(in root: URL) throws -> [String: Int] {
        let pattern = try NSRegularExpression(pattern: #"(?<![A-Za-z0-9_.])Process\(\)"#)
        let repoRoot = root.deletingLastPathComponent().path + "/"
        var counts: [String: Int] = [:]
        let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)
        while let url = enumerator?.nextObject() as? URL {
            guard url.pathExtension == "swift" else { continue }
            let text = try String(contentsOf: url, encoding: .utf8)
            let hits = pattern.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
            if hits > 0 {
                counts[url.path.replacingOccurrences(of: repoRoot, with: ""), default: 0] += hits
            }
        }
        return counts
    }

    @Test("No bare Process() in Sources/ outside the shrink-only allowance")
    func noBareProcessOutsideAllowance() throws {
        let found = try Self.bareProcessCounts(in: Self.sourcesRoot)
        #expect(found == Self.allowance, "bare Process() sites: \(found.sorted { $0.key < $1.key })")
    }
}
