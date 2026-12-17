import XCTest
@testable import Locant

/// specs/license-in-app.md R224 to R228: the trial's days, the reminder, what `profiles` printed, the words.
final class LicenseUseTests: XCTestCase {
    private let seattle: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return calendar
    }()
    private let english = Locale(identifier: "en_US")

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
        seattle.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    // MARK: R226, the trial

    func testTheTrialCountsTheDayItStartsAsDayOne() {
        let start = date(2026, 12, 17)
        XCTAssertEqual(LicenseTrial.day(start: start, now: start, calendar: seattle), 1)
        XCTAssertEqual(LicenseTrial.day(start: start, now: date(2026, 12, 18, 0, 1), calendar: seattle), 2)
    }

    func testTheTrialRunsThroughDay31() {
        let start = date(2026, 12, 17)
        XCTAssertEqual(LicenseTrial.day(start: start, now: date(2027, 1, 16, 23, 59), calendar: seattle), 31)
        XCTAssertFalse(LicenseTrial.hasEnded(start: start, now: date(2027, 1, 16, 23, 59), calendar: seattle))
        XCTAssertTrue(LicenseTrial.hasEnded(start: start, now: date(2027, 1, 17, 0, 0), calendar: seattle))
        XCTAssertEqual(LicenseTrial.lastDay(start: start, calendar: seattle), date(2027, 1, 16, 0, 0))
    }

    func testAStartJustBeforeMidnightStillCountsCalendarDays() {
        let start = date(2026, 12, 17, 23, 59)
        XCTAssertFalse(LicenseTrial.hasEnded(start: start, now: date(2027, 1, 16, 23, 59), calendar: seattle))
        XCTAssertTrue(LicenseTrial.hasEnded(start: start, now: date(2027, 1, 17, 0, 0), calendar: seattle))
    }

    func testADaylightSavingChangeDoesNotMoveTheEnd() {
        // Clocks go forward on Mar 14, 2027, so Mar 1 to Apr 1 is an hour short of 31 full days.
        let start = date(2027, 3, 1, 0, 30)
        XCTAssertFalse(LicenseTrial.hasEnded(start: start, now: date(2027, 3, 31, 23, 59), calendar: seattle))
        XCTAssertTrue(LicenseTrial.hasEnded(start: start, now: date(2027, 4, 1, 0, 0), calendar: seattle))
    }

    func testAClockSetBeforeTheStartCountsAsDayOne() {
        XCTAssertEqual(LicenseTrial.day(start: date(2026, 12, 17), now: date(2026, 11, 1), calendar: seattle), 1)
    }

    // MARK: R227, the reminder

    private func due(_ use: LicenseUse?, start: Date?, last: Date? = nil, now: Date) -> Bool {
        LicenseTrial.reminderIsDue(use: use, start: start, lastReminder: last, now: now, calendar: seattle)
    }

    func testTheReminderWaitsForTheTrialToEnd() {
        let start = date(2026, 12, 17)
        XCTAssertFalse(due(.work, start: start, now: date(2027, 1, 16)))
        XCTAssertTrue(due(.work, start: start, now: date(2027, 1, 17)))
    }

    func testTheReminderComesBackAfterSevenDays() {
        let start = date(2026, 12, 17), last = date(2027, 1, 17)
        XCTAssertFalse(due(.work, start: start, last: last, now: date(2027, 1, 24, 11, 59)))
        XCTAssertTrue(due(.work, start: start, last: last, now: date(2027, 1, 24, 12, 0)))
    }

    func testOnlyWorkWithoutALicenseIsReminded() {
        let start = date(2026, 12, 17), later = date(2027, 6, 1)
        XCTAssertFalse(due(.personal, start: start, now: later))
        XCTAssertFalse(due(.licensed, start: start, now: later))
        XCTAssertFalse(due(nil, start: start, now: later))
        XCTAssertFalse(due(.work, start: nil, now: later))
    }

    // MARK: R225, a managed Mac

    func testAManagedMacIsReadFromTheEnrollmentLine() {
        XCTAssertTrue(ManagedMac.isManaged("Enrolled via DEP: Yes\nMDM enrollment: Yes (User Approved)\nMDM server: https://mdm.example.com/mdm\n"))
        XCTAssertTrue(ManagedMac.isManaged("Enrolled via DEP: No\nMDM enrollment: Yes\n"))
    }

    func testAnythingElseIsNotManaged() {
        XCTAssertFalse(ManagedMac.isManaged("Enrolled via DEP: No\nMDM enrollment: No\n"))
        XCTAssertFalse(ManagedMac.isManaged("Enrolled via DEP: Yes\nMDM enrollment: No\n"), "registered to an organization, not managed")
        XCTAssertFalse(ManagedMac.isManaged("Enrolled via DEP: Yes\n"))
        XCTAssertFalse(ManagedMac.isManaged(""))
    }

    func testAToolThatNeverAnswersIsGivenUpOn() {
        let began = Date()
        XCTAssertNil(ManagedMac.output(of: "/bin/sleep", ["5"], timeout: 0.2))
        XCTAssertLessThan(Date().timeIntervalSince(began), 2)
        XCTAssertNil(ManagedMac.output(of: "/nowhere/profiles", [], timeout: 0.2))
        XCTAssertEqual(ManagedMac.output(of: "/bin/echo", ["MDM enrollment: No"], timeout: 2), "MDM enrollment: No\n")
    }

    // MARK: R224, R228, the words

    func testAnUpdatedInstallHearsThatTheLicenseChanged() {
        XCTAssertTrue(LicenseText.question(updated: true)
            .hasPrefix("Locant’s license changed with this version. Versions up to 1.4.1 stay MIT.\n\nChoose Personal"))
        XCTAssertTrue(LicenseText.question(updated: false).hasPrefix("Choose Personal"))
        XCTAssertTrue(LicenseText.question(updated: false).hasSuffix("By continuing you agree to the license."))
    }

    private func title(_ use: LicenseUse, start: Date?, now: Date) -> String {
        LicenseText.title(use, trialStarted: start, now: now, calendar: seattle, locale: english)
    }

    func testSettingsNamesTheTrialsLastDay() {
        let start = date(2026, 12, 17)
        XCTAssertEqual(title(.personal, start: start, now: start), "Personal")
        XCTAssertEqual(title(.licensed, start: start, now: start), "Work, licensed")
        XCTAssertEqual(title(.work, start: nil, now: start), "Work, 31-day trial")
        XCTAssertEqual(title(.work, start: start, now: date(2027, 1, 16)), "Work, trial until Jan 16")
        XCTAssertEqual(title(.work, start: start, now: date(2027, 1, 17)), "Work, trial ended Jan 16")
    }

    func testTheTermsAreTheRunningVersions() {
        XCTAssertEqual(LicenseText.termsURL(version: AppVersion("1.5.0")).absoluteString,
                       "https://github.com/Malik1942/locant/blob/v1.5.0/README.md#license")
        XCTAssertEqual(LicenseText.termsURL(version: nil).absoluteString, "https://github.com/Malik1942/locant#license")
    }
}
