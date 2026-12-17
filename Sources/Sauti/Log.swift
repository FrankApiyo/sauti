import Foundation
import SautiCore
import os

/// Read with `log stream --level info --predicate 'subsystem == "local.sauti"'`. Only these values are
/// public: fixed step and event names (such as why a dictation was held, which can show that the user
/// spoke under secure input), file steps and file names, error domains and codes, counts (dictations
/// lost at quit, text commands applied), why the keyboard event tap was switched off, and the time of
/// the first key event. None of them holds dictated text. An error's own text is private, and
/// dictated text, word lists, corrections and clipboard contents are never logged.
enum Log {
    private static let subsystem = "local.sauti"
    static let files = Logger(subsystem: subsystem, category: "files")
    static let engine = Logger(subsystem: subsystem, category: "engine")
    static let audio = Logger(subsystem: subsystem, category: "audio")
    static let hotkey = Logger(subsystem: subsystem, category: "hotkey")
    static let login = Logger(subsystem: subsystem, category: "login")
}

extension Logger {
    func problem(_ problem: FileProblem) {
        error("\(problem.summary, privacy: .public)")
    }

    /// `step` is a StaticString so that only a fixed phrase, never user text, is logged in the clear.
    func failure(_ step: StaticString, _ cause: Error, withDescription: Bool = true) {
        let ns = cause as NSError
        let label = step.description
        let code = "\(ns.domain) \(ns.code)"
        guard withDescription else { return error("\(label, privacy: .public) failed: \(code, privacy: .public)") }
        let description = cause.localizedDescription
        error("\(label, privacy: .public) failed: \(code, privacy: .public) \(description, privacy: .private)")
    }
}
