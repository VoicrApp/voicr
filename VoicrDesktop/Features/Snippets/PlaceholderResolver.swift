import Foundation

/// Substitutes `{date}`, `{time}`, and `{clipboard}` placeholders inside a
/// snippet expansion. Pure function with all environment values injected so
/// it is fully testable.
enum PlaceholderResolver {

    static func resolve(
        text: String,
        now: Date,
        locale: Locale = .current,
        timeZone: TimeZone = .current,
        clipboardString: String?
    ) -> String {
        let dateFormat = Date.FormatStyle(
            date: .numeric,
            time: .omitted,
            locale: locale,
            timeZone: timeZone
        )
        let timeFormat = Date.FormatStyle(
            date: .omitted,
            time: .shortened,
            locale: locale,
            timeZone: timeZone
        )

        let dateString = dateFormat.format(now)
        let timeString = timeFormat.format(now)

        return text
            .replacingOccurrences(of: "{date}", with: dateString)
            .replacingOccurrences(of: "{time}", with: timeString)
            .replacingOccurrences(of: "{clipboard}", with: clipboardString ?? "")
    }
}
