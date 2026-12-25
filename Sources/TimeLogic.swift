import Foundation

/// Part of the day, for showing at a glance whether it's a reasonable time to contact someone.
enum DayPhase: String {
    case morning = "Early morning", day = "Daytime", evening = "Evening", night = "Night"

    init(hour: Int) {
        switch hour {
        case 6..<9: self = .morning
        case 9..<18: self = .day
        case 18..<22: self = .evening
        default: self = .night
        }
    }
}

enum TimeMath {
    static func dayPhase(_ date: Date, in tz: TimeZone) -> DayPhase {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        return DayPhase(hour: cal.component(.hour, from: date))
    }

    /// ISO 8601 week number for a 7-day calendar row starting at `rowStart`. ISO weeks belong to the year of their
    /// Thursday, so using the row's Thursday also gives the right week for rows that start on Sunday or Saturday.
    static func isoWeek(ofRowStarting rowStart: Date, in tz: TimeZone = .current) -> Int {
        var iso = Calendar(identifier: .iso8601)
        iso.timeZone = tz
        let toThursday = (5 - iso.component(.weekday, from: rowStart) + 7) % 7
        return iso.component(.weekOfYear, from: iso.date(byAdding: .day, value: toThursday, to: rowStart)!)
    }

    /// Parses user-typed times: "15:30", "3:30 pm", "3pm", "9a", "1530", "930", "12.45", "noon", "midnight".
    static func parse(_ raw: String) -> (hour: Int, minute: Int)? {
        var s = raw.lowercased().filter { !$0.isWhitespace }
        s = s.replacingOccurrences(of: "a.m.", with: "am").replacingOccurrences(of: "p.m.", with: "pm")
        s = s.replacingOccurrences(of: "a.m", with: "am").replacingOccurrences(of: "p.m", with: "pm")
        if s == "noon" { return (12, 0) }
        if s == "midnight" { return (0, 0) }
        if s.isEmpty { return nil }

        var meridiem: Character? = nil
        for suffix in ["am", "pm", "a", "p"] where s.hasSuffix(suffix) {
            meridiem = suffix.first
            s.removeLast(suffix.count)
            break
        }

        var hour: Int
        var minute: Int
        let parts = s.split(separator: ":", omittingEmptySubsequences: false)
            .flatMap { $0.split(separator: ".", omittingEmptySubsequences: false) }
        if parts.count == 2 {
            guard let h = Int(parts[0]), let m = Int(parts[1]),
                  (1...2).contains(parts[0].count), parts[1].count == 2 else { return nil }
            hour = h; minute = m
        } else if parts.count == 1, s.allSatisfy(\.isNumber) {
            switch s.count {
            case 1, 2: hour = Int(s)!; minute = 0
            case 3, 4: hour = Int(s.dropLast(2))!; minute = Int(s.suffix(2))!
            default: return nil
            }
        } else {
            return nil
        }

        guard (0...59).contains(minute) else { return nil }
        if let m = meridiem {
            guard (1...12).contains(hour) else { return nil }
            hour = hour % 12 + (m == "p" ? 12 : 0)
        } else {
            guard (0...23).contains(hour) else { return nil }
        }
        return (hour, minute)
    }

    /// The instant at which the wall clock in `tz` reads hour:minute, on the same `tz`-local day as `reference`.
    static func instant(hour: Int, minute: Int, in tz: TimeZone, sameDayAs reference: Date) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        var c = cal.dateComponents([.year, .month, .day], from: reference)
        c.hour = hour; c.minute = minute; c.second = 0
        return cal.date(from: c) ?? reference
    }

    /// Keeps the wall-clock time of `instant` in `tz` but moves it to the calendar day of `day` (interpreted in `tz`).
    static func instant(_ instant: Date, movedToDayOf day: Date, in tz: TimeZone) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        let t = cal.dateComponents([.hour, .minute], from: instant)
        var c = cal.dateComponents([.year, .month, .day], from: day)
        c.hour = t.hour; c.minute = t.minute; c.second = 0
        return cal.date(from: c) ?? instant
    }

    static func offsetString(_ tz: TimeZone, at date: Date) -> String {
        let secs = tz.secondsFromGMT(for: date)
        let sign = secs < 0 ? "\u{2212}" : "+"
        let a = abs(secs)
        let h = a / 3600, m = (a % 3600) / 60
        return m == 0 ? "UTC\(sign)\(h)" : String(format: "UTC%@%d:%02d", sign, h, m)
    }

    /// Common abbreviations (as World Time Buddy shows them): (standard, daylight).
    static let abbreviations: [String: (String, String)] = [
        "Asia/Kolkata": ("IST", "IST"), "Europe/London": ("GMT", "BST"), "Europe/Dublin": ("GMT", "IST"),
        "Europe/Lisbon": ("WET", "WEST"), "Atlantic/Canary": ("WET", "WEST"), "Europe/Moscow": ("MSK", "MSK"),
        "Europe/Istanbul": ("TRT", "TRT"), "Europe/Minsk": ("MSK", "MSK"),
        "America/New_York": ("EST", "EDT"), "America/Chicago": ("CST", "CDT"), "America/Denver": ("MST", "MDT"),
        "America/Phoenix": ("MST", "MST"), "America/Los_Angeles": ("PST", "PDT"), "America/Anchorage": ("AKST", "AKDT"),
        "America/Adak": ("HST", "HDT"), "Pacific/Honolulu": ("HST", "HST"),
        "America/Toronto": ("EST", "EDT"), "America/Winnipeg": ("CST", "CDT"), "America/Edmonton": ("MST", "MDT"),
        "America/Vancouver": ("PST", "PDT"), "America/Halifax": ("AST", "ADT"), "America/St_Johns": ("NST", "NDT"),
        "America/Regina": ("CST", "CST"), "America/Mexico_City": ("CST", "CST"), "America/Cancun": ("EST", "EST"),
        "America/Tijuana": ("PST", "PDT"), "America/Puerto_Rico": ("AST", "AST"),
        "America/Sao_Paulo": ("BRT", "BRT"), "America/Argentina/Buenos_Aires": ("ART", "ART"),
        "America/Bogota": ("COT", "COT"), "America/Lima": ("PET", "PET"), "America/Santiago": ("CLT", "CLST"),
        "Asia/Tokyo": ("JST", "JST"), "Asia/Seoul": ("KST", "KST"), "Asia/Shanghai": ("CST", "CST"),
        "Asia/Hong_Kong": ("HKT", "HKT"), "Asia/Taipei": ("CST", "CST"), "Asia/Singapore": ("SGT", "SGT"),
        "Asia/Kuala_Lumpur": ("MYT", "MYT"), "Asia/Bangkok": ("ICT", "ICT"), "Asia/Ho_Chi_Minh": ("ICT", "ICT"),
        "Asia/Jakarta": ("WIB", "WIB"), "Asia/Makassar": ("WITA", "WITA"), "Asia/Jayapura": ("WIT", "WIT"),
        "Asia/Manila": ("PHT", "PHT"), "Asia/Dubai": ("GST", "GST"), "Asia/Karachi": ("PKT", "PKT"),
        "Asia/Kathmandu": ("NPT", "NPT"), "Asia/Jerusalem": ("IST", "IDT"), "Asia/Riyadh": ("AST", "AST"),
        "Asia/Qatar": ("AST", "AST"), "Asia/Kuwait": ("AST", "AST"), "Asia/Bahrain": ("AST", "AST"),
        "Australia/Sydney": ("AEST", "AEDT"), "Australia/Melbourne": ("AEST", "AEDT"), "Australia/Hobart": ("AEST", "AEDT"),
        "Australia/Brisbane": ("AEST", "AEST"), "Australia/Adelaide": ("ACST", "ACDT"), "Australia/Darwin": ("ACST", "ACST"),
        "Australia/Perth": ("AWST", "AWST"), "Pacific/Auckland": ("NZST", "NZDT"),
        "Africa/Johannesburg": ("SAST", "SAST"), "Africa/Lagos": ("WAT", "WAT"), "Africa/Nairobi": ("EAT", "EAT"),
        "Africa/Cairo": ("EET", "EEST"),
    ]

    /// Abbreviation such as "IST", "BST", "CEST"; nil when there is no well-known one (only the offset is shown then).
    static func abbreviation(_ tz: TimeZone, at date: Date) -> String? {
        let dst = tz.isDaylightSavingTime(for: date)
        if let pair = abbreviations[tz.identifier] { return dst ? pair.1 : pair.0 }
        let id = tz.identifier
        if id.hasPrefix("Europe/") || id == "Africa/Ceuta" || id == "Arctic/Longyearbyen" {
            let standard = tz.secondsFromGMT(for: date) - Int(tz.daylightSavingTimeOffset(for: date))
            switch standard {
            case 0: return dst ? "WEST" : "WET"
            case 3600: return dst ? "CEST" : "CET"
            case 7200: return dst ? "EEST" : "EET"
            default: break
            }
        }
        if let a = tz.abbreviation(for: date), !a.hasPrefix("GMT"), !a.hasPrefix("UTC"), a.count <= 5 { return a }
        return nil
    }

    /// "IST · UTC+5:30", or just "UTC+9" when there's no well-known abbreviation.
    static func zoneSummary(_ tz: TimeZone, at date: Date) -> String {
        let off = offsetString(tz, at: date)
        return abbreviation(tz, at: date).map { "\($0) · \(off)" } ?? off
    }

    static func timeString(_ date: Date, in tz: TimeZone, locale: Locale = .current) -> String {
        let f = DateFormatter()
        f.locale = locale
        f.timeZone = tz
        f.setLocalizedDateFormatFromTemplate("jmm")
        return f.string(from: date)
    }

    static func dateString(_ date: Date, in tz: TimeZone, locale: Locale = .current) -> String {
        let f = DateFormatter()
        f.locale = locale
        f.timeZone = tz
        f.setLocalizedDateFormatFromTemplate("EEEdMMM")
        return f.string(from: date)
    }

    /// Calendar-day difference of `date` as seen in `tz` versus as seen in `reference` (e.g. +1 = next day).
    static func dayDelta(_ date: Date, in tz: TimeZone, relativeTo reference: TimeZone) -> Int {
        func ymd(_ zone: TimeZone) -> DateComponents {
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = zone
            return cal.dateComponents([.year, .month, .day], from: date)
        }
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        guard let a = utc.date(from: ymd(reference)), let b = utc.date(from: ymd(tz)) else { return 0 }
        return utc.dateComponents([.day], from: a, to: b).day ?? 0
    }
}
