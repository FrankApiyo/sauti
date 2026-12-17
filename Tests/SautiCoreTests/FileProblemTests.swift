import Foundation
import Testing
@testable import SautiCore

@Suite struct FileProblemTests {
    private let folder = URL(fileURLWithPath: "/Users/someone/Library/Application Support/Sauti")

    @Test func theSummaryNamesTheStepTheFileAndTheErrorCode() {
        let problem = FileProblem(.write, folder.appending(path: "settings.json"), CocoaError(.fileWriteNoPermission))
        #expect(problem.summary == "write settings.json: NSCocoaErrorDomain 513")
    }

    /// The summary is logged in the clear, so nothing from the error's text or the file's path may reach it.
    @Test func theSummaryLeavesOutTheErrorTextAndTheFolder() {
        let text = [NSLocalizedDescriptionKey: "dictated words", NSFilePathErrorKey: folder.path]
        let error = NSError(domain: "Test", code: 7, userInfo: text)
        let summary = FileProblem(.decode, folder.appending(path: "history.json"), error).summary
        #expect(summary == "decode history.json: Test 7")
        #expect(!summary.contains("dictated"))
        #expect(!summary.contains("someone"))
    }

    @Test(arguments: [CocoaError.fileNoSuchFile, .fileReadNoSuchFile])
    func aMissingFileIsRecognised(code: CocoaError.Code) {
        #expect(FileProblem.isMissingFile(CocoaError(code)))
    }

    /// POSIX code 4 (EINTR) has the same number as Cocoa's missing-file code.
    @Test func anotherDomainWithAMissingFileCodeIsNotAMissingFile() {
        #expect(!FileProblem.isMissingFile(NSError(domain: NSPOSIXErrorDomain, code: CocoaError.fileNoSuchFile.rawValue)))
    }

    @Test(arguments: [
        CocoaError.fileReadNoPermission, .fileWriteNoPermission, .fileReadInapplicableStringEncoding,
    ])
    func otherFailuresAreNotAMissingFile(code: CocoaError.Code) {
        #expect(!FileProblem.isMissingFile(CocoaError(code)))
    }
}
