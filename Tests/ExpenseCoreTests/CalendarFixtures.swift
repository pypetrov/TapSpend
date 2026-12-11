import Foundation

enum CalendarFixtures {
    static func calendar(_ zone: String, firstWeekday: Int = 2) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        calendar.firstWeekday = firstWeekday
        calendar.minimumDaysInFirstWeek = 4
        return calendar
    }

    static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0, in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    /// "yyyy-MM-dd HH:mm" in the calendar's own time zone, for readable assertions.
    static func text(_ date: Date, in calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return String(format: "%04d-%02d-%02d %02d:%02d", c.year!, c.month!, c.day!, c.hour!, c.minute!)
    }
}

extension CalendarFixtures {
    /// Zones with very different daylight-saving behaviour: none, 1 h, 30 min, half-hour offsets,
    /// southern hemisphere and (historically) a midnight gap.
    static let zones: [String] = [
        "UTC", "Europe/Sofia", "Europe/London", "America/New_York", "America/Sao_Paulo",
        "Australia/Lord_Howe", "Pacific/Auckland", "Asia/Kolkata", "Asia/Kathmandu",
        "America/St_Johns", "Africa/Cairo", "Asia/Tokyo",
    ]

    /// 2012-01-01 to 2040-01-01 in seconds since 1970: after Samoa skipped a day and well before it matters.
    static let instantRange = 1_325_376_000...2_208_988_800
}
