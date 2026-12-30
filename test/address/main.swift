// swiftc mac/PageAddress.swift test/address/main.swift -o /tmp/ll/address && LENS_LYRICS_REPO=Test /tmp/ll/address
import Foundation
var failed = 0
func expect<T: Equatable>(_ name: String, _ got: T, _ want: T) { let ok = got == want; if !ok { failed += 1 }; print(ok ? "PASS" : "FAIL", name, ok ? "" : "got \(got)") }
let mine = "https://your-name.github.io/\(PageAddress.repo)/"
for typed in ["your-name", " Your-Name \n", "@your-name", "github.com/your-name", "https://github.com/your-name/lens-lyrics", "https://www.github.com/your-name?tab=repositories", mine, "your-name.github.io/\(PageAddress.repo)", mine + "#code"] {
    expect("'\(typed.trimmingCharacters(in: .newlines))'", PageAddress.from(typed), mine)
}
for typed in ["", "  ", "two words", "-dash", "double--dash", "me@example", "http://your-name.github.io/lens-lyrics/", String(repeating: "a", count: 40)] {
    expect("rejects '\(typed)'", PageAddress.from(typed), nil)
}
expect("other name", PageAddress.from("me.github.io/lyrics"), "https://me.github.io/lyrics/")
let cases: [(String, PageAddress.Stage)] = [
    ("lens-lyrics.vercel.app", .ready("https://lens-lyrics.vercel.app/")),
    ("example.com", .notFound("https://example.com/")),
    ("two words", .notAName),
    ("github", .needsCopy("github")),
    ("ArminSheibani", .needsPage("arminsheibani")),     // has a public repo called Test with no page
]
var left = cases.count
for (typed, want) in cases {
    PageAddress.check(typed) { got in
        expect("stage for '\(typed)'", got, want)
        left -= 1
        if left == 0 { print(failed == 0 ? "All passed" : "\(failed) failed"); exit(failed == 0 ? 0 : 1) }
    }
}
RunLoop.main.run()
