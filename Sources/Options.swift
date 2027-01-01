import Foundation

/// The Customize menu: a few saved values, each picked from a short list.
struct Option {
    let title: String, key: String
    let choices: [(name: String, value: Int)]
    let standard: Int

    /// The saved value, or the standard one if nothing valid is saved.
    var value: Int {
        guard UserDefaults.standard.object(forKey: key) != nil else { return standard }
        let saved = UserDefaults.standard.integer(forKey: key)
        return choices.contains { $0.value == saved } ? saved : standard
    }

    static let size = Option(title: "Size", key: "catSize", choices: [
        ("Small", 42), ("Medium", 54), ("Large", 72),
    ], standard: 54)
    static let warning = Option(title: "Warning Time", key: "warningSeconds", choices: [
        ("3 Seconds", 3), ("5 Seconds", 5), ("10 Seconds", 10),
    ], standard: 5)
    static let allowance = Option(title: "Ignore a Tab For", key: "allowMinutes", choices: [
        ("As Long as It's Open", 0), ("5 Minutes", 5), ("15 Minutes", 15), ("30 Minutes", 30), ("1 Hour", 60), ("Rest of the Day", 1440),
    ], standard: 0)
    static let breakLength = Option(title: "Break Length", key: "breakMinutes", choices: [
        ("5 Minutes", 5), ("15 Minutes", 15), ("30 Minutes", 30),
    ], standard: 15)
    static let lessons = Option(title: "Chinese Lessons", key: "lessonMinutes", choices: [
        ("Off", 0), ("Every 5 Minutes", 5), ("Every 15 Minutes", 15), ("Every 30 Minutes", 30),
    ], standard: 5)
    static let voice = Option(title: "Say Chinese Aloud", key: "lessonVoice", choices: [
        ("When I Click", 1), ("Never", 0),
    ], standard: 1)
    static let all = [size, warning, allowance, breakLength, lessons, voice]
}
