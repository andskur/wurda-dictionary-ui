import Foundation

/// Builds GitHub issue links for reporting dictionary or inscription data issues.
/// Only the entry identifier is prefilled; no device, usage, or user data is added.
public enum IssueReportURL {
    public static func build(baseURLString: String, entryID: String? = nil) -> URL {
        guard var components = URLComponents(string: baseURLString) else {
            return URL(string: baseURLString)!
        }
        if let entryID = entryID?.trimmingCharacters(in: .whitespacesAndNewlines), !entryID.isEmpty {
            components.queryItems = [
                URLQueryItem(name: "title", value: "Data issue: \(entryID)"),
                URLQueryItem(name: "body", value: "Entry ID: `\(entryID)`\n\nWhat looks wrong?\n"),
            ]
        }
        return components.url ?? URL(string: baseURLString)!
    }

    public static func build(config: AppConfig, entryID: String? = nil) -> URL {
        build(baseURLString: config.issueReportBaseURLString, entryID: entryID)
    }
}
