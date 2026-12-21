import AppKit

/// specs/license-in-app.md: the three alerts about the license. Each is modal, so the caller makes sure no
/// capture is under way (R111).
@MainActor
enum LicensePrompt {
    /// The hint key that keeps R225's question to once per install.
    static let managedHint = "managedMac"

    /// R224: the first thing at launch, on every launch until it is answered.
    static func askAtLaunch(_ preferences: Preferences) {
        guard preferences.licenseUse == nil else { return }
        // The help page opens once, later in a first launch. A Mac that has shown it ran a version under MIT.
        let updated = preferences.hintCount("help") > 0
        let use = ask(LicenseText.questionTitle, LicenseText.question(updated: updated), offersTerms: true)
        preferences.setLicenseUse(use)
        if use == .personal, preferences.hintCount(managedHint) == 0, ManagedMac.isManaged() {
            askAboutManagedMac(preferences)
        }
    }

    /// R225: after Personal on a Mac an organization manages, once.
    static func askAboutManagedMac(_ preferences: Preferences) {
        preferences.markHintShown(managedHint)
        preferences.setLicenseUse(ask(LicenseText.managedTitle, LicenseText.managed, offersTerms: false))
    }

    enum Reply { case getLicense, later, hasLicense }

    /// R227: the trial has ended.
    static func remind() -> Reply {
        let alert = NSAlert()
        alert.messageText = LicenseText.reminderTitle
        alert.informativeText = LicenseText.reminder
        alert.addButton(withTitle: "Get a License")
        alert.addButton(withTitle: "Later")
        alert.addButton(withTitle: "I Have a License")
        NSApp.activate()
        switch alert.runModal() {
        case .alertFirstButtonReturn: return .getLicense
        case .alertThirdButtonReturn: return .hasLicense
        default: return .later
        }
    }

    static func openTerms() {
        NSWorkspace.shared.open(LicenseText.termsURL(version: UpdateCheck.currentVersion))
    }

    /// Personal or Work. Neither is the default button, so Return does not choose one by reflex.
    private static func ask(_ title: String, _ text: String, offersTerms: Bool) -> LicenseUse {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.addButton(withTitle: "Personal").keyEquivalent = ""
        alert.addButton(withTitle: "Work")
        let terms = TermsButtonTarget()
        if offersTerms {
            // Its own target in place of the alert's, so reading the terms does not answer the question.
            let button = alert.addButton(withTitle: "Read License")
            button.target = terms
            button.action = #selector(TermsButtonTarget.open)
        }
        NSApp.activate()
        let response = withExtendedLifetime(terms) { alert.runModal() }
        return response == .alertSecondButtonReturn ? .work : .personal
    }
}

@MainActor
private final class TermsButtonTarget: NSObject {
    @objc func open() { LicensePrompt.openTerms() }
}
