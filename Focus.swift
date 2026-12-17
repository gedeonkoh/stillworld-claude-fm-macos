import Foundation
struct FocusCountdown {
    let name: String
    let end: Date
    init?(name: String, hours: Int, minutes: Int, now: Date = Date()) {
        guard (0...99).contains(hours), (0...59).contains(minutes), hours + minutes > 0 else { return nil }
        let clean = name.components(separatedBy: .controlCharacters).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        self.name = clean.isEmpty ? "TIMER" : String(clean.prefix(64))
        end = now.addingTimeInterval(Double(hours * 3600 + minutes * 60))
    }
    func remaining(at now: Date = Date()) -> Int {
        let seconds = end.timeIntervalSince(now)
        guard seconds.isFinite, seconds > 0 else { return 0 }
        return Int(ceil(min(seconds, 359999)))
    }
    func display(at now: Date = Date()) -> String {
        let n = remaining(at: now)
        if n >= 3600 { return String(format: "%02d:%02d:%02d", n/3600, n/60%60, n%60) }
        return String(format: "%02d:%02d", n/60, n%60)
    }
}
