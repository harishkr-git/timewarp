import Foundation

var failures = 0
func check(_ cond: Bool, _ msg: String, line: Int = #line) {
    if !cond { failures += 1; print("  ✗ line \(line): \(msg)") }
}
func tz(_ id: String) -> TimeZone { TimeZone(identifier: id)! }
let ist = tz("Asia/Kolkata"), lon = tz("Europe/London"), ny = tz("America/New_York"), la = tz("America/Los_Angeles")
let posix = Locale(identifier: "en_US_POSIX")
func hm(_ d: Date, _ z: TimeZone) -> String {
    let f = DateFormatter(); f.locale = posix; f.timeZone = z; f.dateFormat = "yyyy-MM-dd HH:mm"; return f.string(from: d)
}
func at(_ s: String, _ z: TimeZone) -> Date {
    let f = DateFormatter(); f.locale = posix; f.timeZone = z; f.dateFormat = "yyyy-MM-dd HH:mm"; return f.date(from: s)!
}

// Parsing
let cases: [(String, (Int, Int)?)] = [
    ("15:30", (15, 30)), ("3:30 pm", (15, 30)), ("3:30PM", (15, 30)), ("3pm", (15, 0)), ("9a", (9, 0)),
    ("12am", (0, 0)), ("12 pm", (12, 0)), ("12:15 a.m.", (0, 15)), ("1530", (15, 30)), ("930", (9, 30)),
    ("9", (9, 0)), ("0", (0, 0)), ("23:59", (23, 59)), ("12.45", (12, 45)), ("noon", (12, 0)), ("midnight", (0, 0)),
    ("24:00", nil), ("13pm", nil), ("0am", nil), ("9:7", nil), ("9:60", nil), ("abc", nil), ("", nil), ("pm", nil), ("12345", nil),
]
for (input, want) in cases {
    let got = TimeMath.parse(input)
    check(got?.hour == want?.0 && got?.minute == want?.1, "parse(\"\(input)\") = \(String(describing: got)), want \(String(describing: want))")
}

// ISO weeks: 2026 has 53 of them, whichever day the calendar row starts on
for (day, want) in [("2026-12-20", 52), ("2026-12-27", 53), ("2026-12-28", 53), ("2026-12-26", 53),
                    ("2027-01-03", 1), ("2027-01-04", 1), ("2025-12-28", 1), ("2025-12-29", 1), ("2026-06-14", 25)] {
    let got = TimeMath.isoWeek(ofRowStarting: at("\(day) 00:00", ist), in: ist)
    check(got == want, "ISO week of row starting \(day) = \(got), want \(want)")
}

// Day phases, including the boundaries
for (hour, want) in [(0, DayPhase.night), (5, .night), (6, .morning), (8, .morning), (9, .day), (17, .day),
                     (18, .evening), (21, .evening), (22, .night), (23, .night)] {
    check(DayPhase(hour: hour) == want, "phase at \(hour):00")
}
check(TimeMath.dayPhase(at("2026-12-25 14:18", ist), in: ny) == .night, "14:18 IST is night in New York")

// Winter conversion: 10:00 IST on 20 Dec 2026 → 04:30 GMT, 23:30 EST previous day
let w = TimeMath.instant(hour: 10, minute: 0, in: ist, sameDayAs: at("2026-12-20 18:00", ist))
check(hm(w, ist) == "2026-12-20 10:00", "IST \(hm(w, ist))")
check(hm(w, lon) == "2026-12-20 04:30", "London \(hm(w, lon))")
check(hm(w, ny) == "2026-12-19 23:30", "NY \(hm(w, ny))")
check(TimeMath.dayDelta(w, in: ny, relativeTo: ist) == -1, "NY day delta")
check(TimeMath.abbreviation(lon, at: w) == "GMT" && TimeMath.abbreviation(ny, at: w) == "EST", "winter abbrevs")
check(TimeMath.offsetString(ist, at: w) == "UTC+5:30", "IST offset \(TimeMath.offsetString(ist, at: w))")
check(TimeMath.offsetString(ny, at: w) == "UTC\u{2212}5", "NY offset")

// Summer (DST) conversion: 9:00 EDT on 1 Jul 2026 → 14:00 BST, 18:30 IST, 06:00 PDT
let s = TimeMath.instant(hour: 9, minute: 0, in: ny, sameDayAs: at("2026-07-01 12:00", ny))
check(hm(s, lon) == "2026-07-01 14:00", "London summer \(hm(s, lon))")
check(hm(s, ist) == "2026-07-01 18:30", "IST summer \(hm(s, ist))")
check(hm(s, la) == "2026-07-01 06:00", "LA summer \(hm(s, la))")
check(TimeMath.abbreviation(lon, at: s) == "BST" && TimeMath.abbreviation(ny, at: s) == "EDT", "summer abbrevs")
check(TimeMath.offsetString(lon, at: s) == "UTC+1", "London summer offset")

// The gap week where US has switched to DST but UK hasn't (2026-03-08 .. 03-29): London–NY = 4h
let gap = TimeMath.instant(hour: 12, minute: 0, in: lon, sameDayAs: at("2026-03-15 12:00", lon))
check(hm(gap, ny) == "2026-03-15 08:00", "gap week NY \(hm(gap, ny))")

// Typing a time in a zone uses that zone's local date
let lateNY = at("2026-12-19 23:30", ny)   // = 20 Dec 10:00 IST
let typed = TimeMath.instant(hour: 8, minute: 0, in: ny, sameDayAs: lateNY)
check(hm(typed, ny) == "2026-12-19 08:00", "typed in NY keeps NY date \(hm(typed, ny))")

// Moving to another calendar day keeps wall time
let moved = TimeMath.instant(at("2026-12-20 15:45", ist), movedToDayOf: at("2027-01-05 00:00", ist), in: ist)
check(hm(moved, ist) == "2027-01-05 15:45", "moved \(hm(moved, ist))")

// World data: every country, grouped zones, search
let world = World.load(path: "/usr/share/zoneinfo/zone.tab", locale: Locale(identifier: "en_US"))
let wc = Dictionary(uniqueKeysWithValues: world.map { ($0.code, $0) })
check(world.count >= 240, "country count \(world.count)")
check(world.allSatisfy { !$0.options.isEmpty && TimeZone(identifier: $0.defaultZone) != nil }, "every country has a valid zone")
let us = wc["US"]!
check(us.defaultZone == "America/New_York", "US default \(us.defaultZone)")
check(us.options.map(\.id) == ["America/New_York", "America/Chicago", "America/Denver", "America/Phoenix",
                                 "America/Los_Angeles", "America/Anchorage", "America/Adak", "Pacific/Honolulu"],
      "US options \(us.options.map(\.id))")
check(us.options[0].label == "Eastern · New York", "US label \(us.options[0].label)")
check(us.option(containing: "America/Detroit")?.id == "America/New_York", "Detroit merges into Eastern")
check(wc["AU"]!.defaultZone == "Australia/Sydney", "AU default \(wc["AU"]!.defaultZone)")
check(wc["CA"]!.defaultZone == "America/Toronto", "CA default")
check(wc["RU"]!.defaultZone == "Europe/Moscow", "RU default")
check(wc["IN"]!.options.count == 1 && wc["IN"]!.defaultZone == "Asia/Kolkata", "India single zone")
check(wc["JP"]!.name == "Japan" && wc["JP"]!.flag == "🇯🇵", "Japan name/flag")
check(World.search("tokyo", in: world).first?.country.code == "JP", "search city tokyo")
check(World.search("uk", in: world).first?.country.code == "GB", "search alias uk")
check(World.search("ger", in: world).first?.country.code == "DE", "search prefix ger")
let chi = World.search("chicago", in: world).first
check(chi?.country.code == "US" && chi?.zone == "America/Chicago", "search chicago → US Central")
let det = World.search("detroit", in: world).first
check(det?.zone == "America/New_York", "search detroit → Eastern")
check(World.search("", in: world).count == world.count, "empty search lists all")
check(World.search("zzzz", in: world).isEmpty, "no match")

// Local-zone detection (handles renamed zones and merged zones)
check(World.isLocal(Place(country: "IN", zone: "Asia/Kolkata"), current: tz("Asia/Calcutta")), "Calcutta = Kolkata")
check(World.isLocal(Place(country: "IN", zone: "Asia/Kolkata"), current: ist), "Kolkata local")
check(!World.isLocal(Place(country: "GB", zone: "Europe/London"), current: ist), "London not local in India")
check(World.isLocal(Place(country: "US", zone: "America/New_York"), current: tz("America/Detroit")), "Detroit Mac → Eastern row")
check(!World.isLocal(Place(country: "US", zone: "America/Chicago"), current: ny), "Chicago not local in NY")

// Abbreviations
let jul = at("2027-07-01 12:00", ist)
check(TimeMath.zoneSummary(tz("Europe/Paris"), at: jul) == "CEST · UTC+2", "Paris summer \(TimeMath.zoneSummary(tz("Europe/Paris"), at: jul))")
check(TimeMath.zoneSummary(tz("Asia/Tokyo"), at: jul) == "JST · UTC+9", "Tokyo")
check(TimeMath.zoneSummary(tz("Asia/Kathmandu"), at: jul) == "NPT · UTC+5:45", "Kathmandu")
check(TimeMath.zoneSummary(tz("Australia/Sydney"), at: w) == "AEDT · UTC+11", "Sydney Dec")
check(TimeMath.zoneSummary(tz("Asia/Ulaanbaatar"), at: jul) == "UTC+8", "no abbreviation → offset only: \(TimeMath.zoneSummary(tz("Asia/Ulaanbaatar"), at: jul))")

// Places persistence
let suite = UserDefaults(suiteName: "timecal.tests")!
suite.removePersistentDomain(forName: "timecal.tests")
check(Places.load(suite) == Places.defaults, "defaults")
let custom = [Place(country: "JP", zone: "Asia/Tokyo"), Place(country: "US", zone: "America/Chicago")]
Places.save(custom, suite)
check(Places.load(suite) == custom, "round trip")
suite.removePersistentDomain(forName: "timecal.tests")
suite.set(4, forKey: "zone.us")
check(Places.load(suite)[2].zone == "America/Los_Angeles", "migrates old US pick")
suite.removePersistentDomain(forName: "timecal.tests")

// Settings export / import
let file = SettingsFile(places: [Place(country: "IN", zone: "Asia/Kolkata"), Place(country: "JP", zone: "Asia/Tokyo")], weekStart: 2)
let data = try! file.encoded()
let text = String(data: data, encoding: .utf8)!
check(text.contains("\"Asia/Kolkata\"") && text.contains("\"app\" : \"TimeWarp\""), "export is readable JSON: \(text)")
let back = try! SettingsFile.decode(data)
check(back.settings == file && back.skipped == 0, "round trip")
let messy = """
{"app":"TimeWarp","version":1,"weekStart":9,"places":[{"country":"IN","zone":"Asia/Kolkata"},{"country":"XX","zone":"Mars/Olympus"},{"country":"","zone":"Europe/London"}]}
""".data(using: .utf8)!
let cleaned = try! SettingsFile.decode(messy)
check(cleaned.settings.places == [Place(country: "IN", zone: "Asia/Kolkata")] && cleaned.skipped == 2, "invalid entries skipped")
check(cleaned.settings.weekStart == nil, "bad weekStart ignored")
let many = SettingsFile(places: Array(repeating: Place(country: "GB", zone: "Europe/London"), count: 14), weekStart: nil)
let capped = try! SettingsFile.decode(try! many.encoded())
check(capped.settings.places.count == Places.maxCount && capped.skipped == 4, "capped at max")
func throwsError(_ d: Data) -> Bool { (try? SettingsFile.decode(d)) == nil }
check(throwsError("hello".data(using: .utf8)!), "garbage rejected")
check(throwsError(#"{"app":"Other","version":1,"places":[{"country":"IN","zone":"Asia/Kolkata"}]}"#.data(using: .utf8)!), "other app rejected")
check(throwsError(#"{"app":"TimeWarp","version":1,"places":[{"country":"XX","zone":"Nope/Nope"}]}"#.data(using: .utf8)!), "no valid places rejected")

print(failures == 0 ? "  ✓ all tests passed" : "  \(failures) test(s) FAILED")
exit(failures == 0 ? 0 : 1)
