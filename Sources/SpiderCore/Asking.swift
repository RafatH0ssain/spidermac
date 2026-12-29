import Foundation

/// When SpiderMac may ask the user something. Each question comes once.
public enum Asking {
    /// "Keep her here after a restart?", once she has shown what she does.
    public static func toKeepHer(caught: Int, since firstLaunch: Date?, now: Date, asked: Bool, opensAtLogin: Bool) -> Bool {
        guard let firstLaunch, !asked, !opensAtLogin else { return false }
        return caught >= 3 && now.timeIntervalSince(firstLaunch) >= 600
    }
}
