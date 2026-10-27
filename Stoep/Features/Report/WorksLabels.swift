import OSLog
import SwiftUI

/// Labels for upcoming-works codes (spec v2 §8.1). Unknown codes fall back to a generic label and are logged.
enum WorkType {
    static func title(for code: String) -> LocalizedStringKey {
        switch code {
        case "building_permit": return "Building permit"
        case "demolition": return "Demolition"
        case "zoning_plan": return "Zoning plan"
        case "infrastructure": return "Infrastructure"
        case "other": return "Other works"
        default:
            UnknownCode.log("work type", code)
            return "Other works"
        }
    }
}

enum WorkStatus {
    static func title(for code: String) -> LocalizedStringKey {
        switch code {
        case "applied": return "Applied for"
        case "granted": return "Granted"
        case "objection_period": return "Open for objections"
        case "in_progress": return "In progress"
        case "planned": return "Planned"
        default:
            UnknownCode.log("work status", code)
            return "Status unknown"
        }
    }
}

enum UnknownCode {
    private static let logger = Logger(subsystem: "com.medetzhakupov.stoep", category: "codes")

    static func log(_ kind: StaticString, _ code: String) {
        logger.notice("Unknown \(kind, privacy: .public) code: \(code, privacy: .public)")
    }
}
