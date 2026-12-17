import Testing
@testable import SautiCore

@Suite struct WordListFileTests {
    private func terms(_ text: String, corrections: String = "") -> [String] {
        WordListFile.terms(from: text, corrections: Replacements.parse(corrections))
    }

    @Test func linesAreTrimmedAndCommentsBlanksAndRepeatsDropped() {
        #expect(terms("# a comment\n  Terraform  \n\nKubernetes\nTerraform\n") == ["Terraform", "Kubernetes"])
    }

    @Test func writtenFormsOfCorrectionsFollowTheList() {
        #expect(terms("Terraform\n", corrections: "rip grep => ripgrep\nterra form => Terraform") == ["Terraform", "ripgrep"])
    }

    /// The speech engine skips terms shorter than three characters, so the list leaves them out.
    @Test(arguments: ["PR", "QA", "S3", "X"])
    func aListTermUnderThreeCharactersIsLeftOut(short: String) {
        #expect(terms("Terraform\n\(short)\nKPI\n") == ["Terraform", "KPI"])
    }

    @Test func aCorrectionWrittenFormUnderThreeCharactersIsLeftOut() {
        #expect(terms("Terraform\n", corrections: "p r => PR\nk p i => KPI") == ["Terraform", "KPI"])
    }

    @Test func everyDefaultTermIsLongEnoughToBoost() {
        let lines = DefaultLists.vocabulary.split(separator: "\n").map(String.init).filter { !$0.hasPrefix("#") }
        #expect(lines.contains("GitHub"))
        #expect(lines.allSatisfy { $0.count >= 3 })
        #expect(terms(DefaultLists.vocabulary) == lines)
    }

    @Test func theDefaultListSaysShortTermsAreIgnored() {
        let header = "# Words under 3 characters are ignored: add them as corrections instead."
        #expect(DefaultLists.vocabulary.contains(header))
    }
}
