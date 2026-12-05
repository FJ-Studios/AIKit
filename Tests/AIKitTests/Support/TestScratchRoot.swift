import CoreKitTestSupport
import Foundation

/// Where AIKit's tests write: the package's own CoreKit `TestScratch` sandbox, never the OS temp directory.
let testScratchRoot: URL = {
    let root = TestScratch.forPackage().scratchRoot(scope: "aikit-tests")
    try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    return root
}()
