import Foundation

/// Adaptive calendar-aware date formatter reusable across Manuscripts, Bookshelf, and Revision lists.
/// Uses `Calendar` natural-day boundaries in the user's local timezone rather than fixed 24-hour intervals.
public enum FolioDateFormatter {
    public static func adaptiveString(
        for date: Date,
        relativeTo now: Date = Date(),
        calendar: Calendar = .current,
        locale: Locale = .current,
        yesterdayLabel: String
    ) -> String {
        var cal = calendar
        cal.locale = locale

        if cal.isDate(date, inSameDayAs: now) {
            let formatter = DateFormatter()
            formatter.calendar = cal
            formatter.locale = locale
            formatter.timeZone = cal.timeZone
            formatter.dateStyle = .none
            formatter.timeStyle = .short
            return formatter.string(from: date)
        }

        if let yesterday = cal.date(byAdding: .day, value: -1, to: now),
           cal.isDate(date, inSameDayAs: yesterday) {
            return yesterdayLabel
        }

        let formatter = DateFormatter()
        formatter.calendar = cal
        formatter.locale = locale
        formatter.timeZone = cal.timeZone

        if cal.isDate(date, equalTo: now, toGranularity: .year) {
            formatter.setLocalizedDateFormatFromTemplate("MMMd")
        } else {
            formatter.setLocalizedDateFormatFromTemplate("yMMMd")
        }
        return formatter.string(from: date)
    }
}
