// swiftc mac/PageAddress.swift test/address/main.swift -o /tmp/ll/address && /tmp/ll/address
import Foundation
var failed = 0
func expect<T: Equatable>(_ name: String, _ got: T, _ want: T) { let ok = got == want; if !ok { failed += 1 }; print(ok ? "PASS" : "FAIL", name, ok ? "" : "got \(got)") }
let mine = "https://your-name.github.io/lens-lyrics/"
for typed in ["your-name", " Your-Name \n", "@your-name", "github.com/your-name", "https://github.com/your-name/lens-lyrics", "https://www.github.com/your-name?tab=repositories", mine, "your-name.github.io/lens-lyrics", mine + "#code"] {
    expect("'\(typed.trimmingCharacters(in: .newlines))'", PageAddress.from(typed), mine)
}
for typed in ["", "  ", "two words", "-dash", "double--dash", "me@example", "http://your-name.github.io/lens-lyrics/", String(repeating: "a", count: 40)] {
    expect("rejects '\(typed)'", PageAddress.from(typed), nil)
}
expect("other name", PageAddress.from("me.github.io/lyrics"), "https://me.github.io/lyrics/")
var left = 2
func finish() { left -= 1; if left == 0 { print(failed == 0 ? "All passed" : "\(failed) failed"); exit(failed == 0 ? 0 : 1) } }
PageAddress.find("lens-lyrics.vercel.app") { expect("finds a real page", (try? $0.get()) ?? "", "https://lens-lyrics.vercel.app/"); finish() }
PageAddress.find("github") { r in if case .failure(.notFound) = r { print("PASS no page explained") } else { failed += 1; print("FAIL", r) }; finish() }
RunLoop.main.run()
