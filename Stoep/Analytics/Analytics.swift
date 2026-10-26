import OSLog

enum AnalyticsEvent: String {
    case reportCreated = "report_created"
    case shareUsed = "share_used"
    case lockedSectionTapped = "locked_section_tapped"
    case passSheetShown = "pass_sheet_shown"
    case passPurchased = "pass_purchased"
    case passExtended = "pass_extended"
    case passRestored = "pass_restored"
    /// Structured log for listing links we couldn't read an address from.
    case parseFailed = "parse_failed"
}

/// Structured event log. Swap the body for a real analytics backend later; call sites stay the same.
enum Analytics {
    private static let log = Logger(subsystem: "com.medetzhakupov.stoep", category: "analytics")

    static func track(_ event: AnalyticsEvent, _ properties: [String: String] = [:]) {
        let props = properties.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " ")
        log.info("event=\(event.rawValue, privacy: .public) \(props, privacy: .public)")
    }
}
