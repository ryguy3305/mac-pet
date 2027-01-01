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
// Chinese.
let words = Chinese.words, start = Date(timeIntervalSince1970: 1_000_000)
expect(words.count > 250, "has words")
expect(Set(words.map(\.hanzi)).count == words.count && Set(words.map(\.meaning)).count == words.count, "no two words or meanings are the same")
expect(words.allSatisfy { !$0.hanzi.isEmpty && $0.hanzi.unicodeScalars.allSatisfy { (0x4E00...0x9FFF).contains($0.value) } }, "only hanzi")
var known: [String: Chinese.Progress] = [:]
expect(Chinese.next(in: words, known, now: start) == .new(words[0]), "starts at the top")
Chinese.shown(words[0], in: &known, now: start)
expect(Chinese.next(in: words, known, now: start) == .new(words[1]), "nothing due, so a new word")
expect(Chinese.next(in: words, known, now: start + 200) == .question(words[0], reversed: false), "then it is asked")
Chinese.answered(words[0], correctly: true, in: &known, now: start + 1)
expect(known[words[0].hanzi]?.step == 1, "too soon to count")
var clock = start
for step in 2...9 {
    clock = known[words[0].hanzi]!.due
    Chinese.answered(words[0], correctly: true, in: &known, now: clock)
    expect(known[words[0].hanzi]?.step == min(step, Chinese.waits.count - 1), "moves up to \(step)")
}
expect(Chinese.next(in: words, known, now: known[words[0].hanzi]!.due) == .question(words[0], reversed: true), "harder later on")
Chinese.answered(words[0], correctly: false, in: &known, now: clock)
expect(known[words[0].hanzi]?.step == 1, "forgotten, so it starts over")
for w in words.prefix(Chinese.mostShaky) { Chinese.shown(w, in: &known, now: start) }
expect(Chinese.next(in: words, known, now: start) == nil, "no more new words while many are shaky")
expect(Chinese.next(in: words, known, now: start, eager: true) != nil, "unless asked")
for w in words {
    let c = Chinese.choices(for: w, in: words, known)
    expect(c.count == 4 && Set(c.map(\.meaning)).count == 4 && c.contains(w), "four different answers")
}
print(failed == 0 ? "all passed" : "\(failed) failed")
exit(failed == 0 ? 0 : 1)
