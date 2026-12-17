import Foundation

/// A file step that failed, kept to what is safe to log in the clear: the step, the file's
/// name and the error's domain and code. The folder and the error's text are left out.
public struct FileProblem: Error, Equatable, Sendable {
    public enum Step: String, Sendable {
        case read, decode, write, delete, createFolder
    }

    public let step: Step
    public let file: String
    public let domain: String
    public let code: Int

    public init(_ step: Step, _ url: URL, _ error: Error) {
        let ns = error as NSError
        self.step = step
        file = url.lastPathComponent
        domain = ns.domain
        code = ns.code
    }

    public var summary: String { "\(step.rawValue) \(file): \(domain) \(code)" }

    public static func isMissingFile(_ error: Error) -> Bool {
        let ns = error as NSError
        let missing = [CocoaError.fileNoSuchFile.rawValue, CocoaError.fileReadNoSuchFile.rawValue]
        return ns.domain == NSCocoaErrorDomain && missing.contains(ns.code)
    }
}
