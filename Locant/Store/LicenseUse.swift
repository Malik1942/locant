import Foundation

/// specs/license-in-app.md R224: how the person said they use Locant. Stored on this Mac and sent nowhere.
enum LicenseUse: String, CaseIterable, Sendable {
    case personal
    /// Work on the 31-day trial, or after it.
    case work
    /// Work with a commercial license. Locant takes the person's word for it (R227).
    case licensed
}

/// R226, R227: the trial for work, counted in calendar days, and when its end is said again.
enum LicenseTrial {
    /// LICENSE-TRIAL.md allows "less than 32 consecutive calendar days".
    static let days = 31
    static let reminderInterval: TimeInterval = 7 * 24 * 60 * 60

    /// 1 on the day the trial started, and on any day before it when the clock was set back.
    static func day(start: Date, now: Date = .now, calendar: Calendar = .current) -> Int {
        let passed = calendar.dateComponents([.day], from: calendar.startOfDay(for: start), to: calendar.startOfDay(for: now)).day ?? 0
        return max(passed, 0) + 1
    }

    static func hasEnded(start: Date, now: Date = .now, calendar: Calendar = .current) -> Bool {
        day(start: start, now: now, calendar: calendar) > days
    }

    /// The start of day 31.
    static func lastDay(start: Date, calendar: Calendar = .current) -> Date {
        let first = calendar.startOfDay(for: start)
        return calendar.date(byAdding: .day, value: days - 1, to: first) ?? first
    }

    static func reminderIsDue(use: LicenseUse?, start: Date?, lastReminder: Date?, now: Date = .now, calendar: Calendar = .current) -> Bool {
        guard use == .work, let start, hasEnded(start: start, now: now, calendar: calendar) else { return false }
        guard let lastReminder else { return true }
        return now.timeIntervalSince(lastReminder) >= reminderInterval
    }
}

/// R225: whether an organization manages this Mac, read on this Mac with no administrator rights. What the
/// tool printed is dropped once it is read.
enum ManagedMac {
    static let timeout: TimeInterval = 2

    /// The answer is worth one more question and nothing else: a university's Mac is managed too.
    static func isManaged() -> Bool {
        output(of: "/usr/bin/profiles", ["status", "-type", "enrollment"], timeout: timeout).map(isManaged) ?? false
    }

    /// "MDM enrollment: Yes (User Approved)". A Mac registered to an organization but not managed says No there.
    static func isManaged(_ output: String) -> Bool {
        let key = "MDM enrollment:"
        return output.split(separator: "\n").contains { line in
            line.hasPrefix(key) && line.dropFirst(key.count).trimmingCharacters(in: .whitespaces).hasPrefix("Yes")
        }
    }

    /// A tool's standard output, or nil when it fails or takes longer than `timeout`. The few lines here are
    /// well under a pipe's buffer, so waiting before reading cannot stall the tool.
    static func output(of tool: String, _ arguments: [String], timeout: TimeInterval) -> String? {
        let process = Process()
        process.executableURL = URL(filePath: tool)
        process.arguments = arguments
        let out = Pipe()
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = out
        process.standardError = FileHandle.nullDevice
        let done = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in done.signal() }
        do { try process.run() } catch { return nil }
        if done.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            return nil
        }
        guard process.terminationStatus == 0 else { return nil }
        return String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    }
}

/// R224 to R228: every sentence about the license, and where its links go.
enum LicenseText {
    static let questionTitle = "How will you use Locant?"
    static let managedTitle = "An organization manages this Mac"
    static let managed = "If you use Locant for that organization’s work, choose Work. Schools, charities, public research groups, and government stay on Personal."
    static let reminderTitle = "Your 31-day trial has ended"
    static let reminder = "Using Locant for work now needs a commercial license. If you no longer use it for work, choose Personal in Settings › General."

    /// `updated`: this Mac ran a version under MIT, so the change is said first.
    static func question(updated: Bool) -> String {
        let change = "Locant’s license changed with this version. Versions up to 1.4.1 stay MIT."
        let personal = "Choose Personal for your own projects, including products you sell on your own, or if you are at a school, a charity, a public research group, or in government."
        let work = "Choose Work for an employer, a client, or a company of two or more. It is free for 31 days, then needs a commercial license."
        let agreement = "By continuing you agree to the license."
        return ((updated ? [change] : []) + [personal, work, agreement]).joined(separator: "\n\n")
    }

    /// R228: the pop-up's items. Work names the trial's last day once it has one.
    static func title(_ use: LicenseUse, trialStarted: Date?, now: Date = .now, calendar: Calendar = .current, locale: Locale = .current) -> String {
        switch use {
        case .personal: return "Personal"
        case .licensed: return "Work, licensed"
        case .work:
            guard let trialStarted else { return "Work, 31-day trial" }
            var style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
            style = style.month(.abbreviated).day()
            let last = LicenseTrial.lastDay(start: trialStarted, calendar: calendar).formatted(style)
            return LicenseTrial.hasEnded(start: trialStarted, now: now, calendar: calendar) ? "Work, trial ended \(last)" : "Work, trial until \(last)"
        }
    }

    /// Where Get a License goes. A page with a price can replace it.
    static let contactURL = URL(string: "https://www.malikzhang.com/#contact")!

    /// The License section of the README as the running version shipped it.
    static func termsURL(version: AppVersion?) -> URL {
        guard let version else { return URL(string: "https://github.com/Malik1942/locant#license")! }
        return URL(string: "https://github.com/Malik1942/locant/blob/v\(version)/README.md#license")!
    }
}
