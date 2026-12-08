import Foundation

struct RelativeTimeFormatter {
  private static let formatter: RelativeDateTimeFormatter = {
    let formatter = RelativeDateTimeFormatter()
    formatter.unitsStyle = .abbreviated
    return formatter
  }()

  static func string(from date: Date, now: Date = Date()) -> String {
    formatter.localizedString(for: date, relativeTo: now)
  }

  /// House style: "just now", "48 s ago", "12 min ago", "3 h ago", "2 d ago".
  static func ago(_ date: Date, now: Date = Date()) -> String {
    let seconds = max(0, Int(now.timeIntervalSince(date)))
    if seconds < 5 { return "just now" }
    if seconds < 60 { return "\(seconds) s ago" }
    if seconds < 3600 { return "\(seconds / 60) min ago" }
    if seconds < 86_400 { return "\(seconds / 3600) h ago" }
    return "\(seconds / 86_400) d ago"
  }

  /// "48 s", "2 min 5 s".
  static func duration(_ interval: TimeInterval) -> String {
    let total = max(0, Int(interval.rounded()))
    if total < 60 { return "\(total) s" }
    let seconds = total % 60
    return seconds == 0 ? "\(total / 60) min" : "\(total / 60) min \(seconds) s"
  }
}
