import Foundation
var failed = 0
func check(_ a: String?, _ b: String?, line: Int = #line) { if a != b { failed += 1; print("line \(line): got \(a ?? "nil"), wanted \(b ?? "nil")") } }
let s = Blocklist.defaultSites + ["example.org/fun"]
check(Blocklist.normalize(" https://www.Reddit.com/r/all/ "), "reddit.com/r/all")
check(Blocklist.normalize("nonsense"), nil)
check(Blocklist.normalize("about:blank"), nil)
check(Blocklist.match(url: "https://www.youtube.com/watch?v=1", in: s), "youtube.com")
check(Blocklist.match(url: "https://old.reddit.com/r/x", in: s), "reddit.com")
check(Blocklist.match(url: "https://netflix.com", in: s), "netflix.com")
check(Blocklist.match(url: "https://x.com:443/home", in: s), "x.com")
// Lookalikes and mentions must not match.
check(Blocklist.match(url: "https://dropbox.com/x.com", in: s), nil)
check(Blocklist.match(url: "https://google.com/search?q=youtube.com", in: s), nil)
check(Blocklist.match(url: "chrome://newtab/", in: s), nil)
check(Blocklist.match(url: "file:///Users/me/x.com", in: s), nil)
check(Blocklist.match(url: "https://example.org/fun/1", in: s), "example.org/fun")
check(Blocklist.match(url: "https://example.org/funding", in: s), nil)
check(Blocklist.match(app: "com.valvesoftware.steam.helper", in: Blocklist.defaultApps), "com.valvesoftware.steam")
check(Blocklist.match(app: "com.valvesoftware.steamlink", in: Blocklist.defaultApps), nil)

check(Blocklist.family("twitter.com"), Blocklist.family("x.com"))
check(Blocklist.family("reddit.com"), "reddit.com")
// Carrying and throwing.
func expect(_ ok: Bool, _ what: String) { if !ok { failed += 1; print("failed: \(what)") } }
let area = CGRect(x: 0, y: 0, width: 1400, height: 800)
func release(_ f: inout Flight) -> CGFloat {
    var t: CGFloat = 0
    while !f.isSettled, t < 10 {
        f.step(1 / 60, hand: nil, area: area); t += 1 / 60
        expect(area.insetBy(dx: -0.01, dy: -0.01).contains(f.position), "stays on screen")
    }
    return t
}
var gentle = Flight(at: CGPoint(x: 300, y: 300))
for i in 0..<90 { gentle.step(1 / 60, hand: CGPoint(x: 300 + min(i, 60) * 5, y: 700), area: area) }
_ = release(&gentle)
expect(hypot(gentle.position.x - 600, gentle.position.y - 700) < 3, "stays where he is put down: \(gentle.position)")
for (dx, dy) in [(40.0, 0.0), (-40, 25), (0, -60), (90, 90)] {
    var f = Flight(at: CGPoint(x: 700, y: 400))
    for i in 1...10 { f.step(1 / 60, hand: CGPoint(x: 700 + dx * Double(i), y: 400 + dy * Double(i)), area: area) }
    expect(abs(f.angle) > 0.1 || dx == 0, "swings when carried")
    let t = release(&f)
    expect(t > 0.2 && t < 3.5, "throw settles in \(t)s")
}
print(failed == 0 ? "all passed" : "\(failed) failed")
exit(failed == 0 ? 0 : 1)
