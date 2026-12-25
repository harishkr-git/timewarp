import Foundation

/// A time-zone choice inside a country. Zones that behave identically (same offsets all year) are merged.
struct ZoneOption {
    let id: String              // representative IANA identifier
    let members: [String]       // all IANA identifiers merged into this option
    let label: String           // e.g. "Eastern · New York" or "Tokyo"
    var timeZone: TimeZone { TimeZone(identifier: id) ?? .current }
}

struct Country {
    let code: String            // ISO 3166 code, e.g. "IN"
    let name: String            // localized name, e.g. "India"
    let flag: String
    let options: [ZoneOption]   // ordered east → west
    let defaultZone: String
    let aliases: [String]

    func option(containing zone: String) -> ZoneOption? {
        options.first { $0.id == zone || $0.members.contains(zone) }
    }
}

/// One configured row: a country plus the chosen zone in it.
struct Place: Codable, Equatable {
    var country: String
    var zone: String
}

struct SearchResult {
    let country: Country
    let zone: String
    let subtitle: String
}

enum World {
    static let countries: [Country] = load()
    static let byCode: [String: Country] = Dictionary(uniqueKeysWithValues: countries.map { ($0.code, $0) })

    /// Well-known cities preferred as the representative / default zone of a country.
    static let preferred: [String] = [
        "America/New_York", "America/Chicago", "America/Denver", "America/Phoenix", "America/Los_Angeles",
        "America/Anchorage", "America/Adak", "Pacific/Honolulu",
        "America/Toronto", "America/Winnipeg", "America/Edmonton", "America/Vancouver", "America/Halifax",
        "America/St_Johns", "America/Regina",
        "Australia/Sydney", "Australia/Brisbane", "Australia/Adelaide", "Australia/Darwin", "Australia/Perth",
        "Europe/Moscow", "America/Sao_Paulo", "America/Manaus", "America/Mexico_City", "America/Tijuana",
        "America/Cancun", "Europe/Madrid", "Atlantic/Canary", "Europe/Lisbon", "Asia/Jakarta", "Pacific/Auckland",
        "Asia/Almaty", "Europe/Kyiv", "Europe/Kiev", "America/Argentina/Buenos_Aires", "America/Santiago",
        "Asia/Shanghai", "Europe/Berlin", "Africa/Johannesburg",
    ]

    /// Region names shown before the city, World Time Buddy style.
    static let regionNames: [String: String] = [
        "America/New_York": "Eastern", "America/Chicago": "Central", "America/Denver": "Mountain",
        "America/Phoenix": "Arizona", "America/Los_Angeles": "Pacific", "America/Anchorage": "Alaska",
        "America/Adak": "Aleutian", "Pacific/Honolulu": "Hawaii",
        "America/Toronto": "Eastern", "America/Winnipeg": "Central", "America/Edmonton": "Mountain",
        "America/Vancouver": "Pacific", "America/Halifax": "Atlantic", "America/St_Johns": "Newfoundland",
        "America/Regina": "Saskatchewan",
        "Australia/Sydney": "NSW · VIC · TAS", "Australia/Brisbane": "Queensland", "Australia/Adelaide": "South Australia",
        "Australia/Darwin": "Northern Territory", "Australia/Perth": "Western Australia",
    ]

    static let aliasTable: [String: [String]] = [
        "GB": ["uk", "england", "britain", "great britain", "scotland", "wales", "northern ireland"],
        "US": ["usa", "america", "united states of america", "new jersey", "california", "texas", "florida"],
        "AE": ["uae", "emirates"], "NL": ["holland"], "KR": ["korea", "south korea"], "KP": ["north korea"],
        "RU": ["russia"], "CZ": ["czech republic"], "CI": ["ivory coast"], "MM": ["burma"],
        "VN": ["vietnam"], "TW": ["taiwan"], "IR": ["iran"], "SY": ["syria"], "LA": ["laos"],
        "TR": ["turkey", "turkiye"], "SZ": ["swaziland"], "MK": ["macedonia"], "CD": ["congo", "drc"],
        "CG": ["congo"], "BO": ["bolivia"], "VE": ["venezuela"], "TZ": ["tanzania"],
    ]

    /// Old and new names of the same zone.
    static let renamed: [String: String] = [
        "Asia/Calcutta": "Asia/Kolkata", "Europe/Kiev": "Europe/Kyiv", "Asia/Saigon": "Asia/Ho_Chi_Minh",
        "Asia/Katmandu": "Asia/Kathmandu", "Asia/Rangoon": "Asia/Yangon", "America/Buenos_Aires": "America/Argentina/Buenos_Aires",
        "Pacific/Truk": "Pacific/Chuuk", "Atlantic/Faeroe": "Atlantic/Faroe", "America/Godthab": "America/Nuuk",
        "US/Eastern": "America/New_York", "US/Central": "America/Chicago", "US/Mountain": "America/Denver",
        "US/Pacific": "America/Los_Angeles", "GB": "Europe/London",
    ]

    static func canonical(_ id: String) -> String { renamed[id] ?? id }

    /// True when the place's zone is the Mac's own time zone (or merged with it in the same country).
    static func isLocal(_ place: Place, current: TimeZone = .current) -> Bool {
        let cur = canonical(current.identifier)
        let zone = canonical(place.zone)
        if zone == cur { return true }
        guard let c = byCode[place.country], let o = c.option(containing: place.zone) else { return false }
        return o.members.map(canonical).contains(cur)
    }

    static func flag(_ code: String) -> String {
        String(String.UnicodeScalarView(code.uppercased().unicodeScalars.compactMap {
            UnicodeScalar(127397 + $0.value)
        }))
    }

    static func cityName(_ id: String) -> String {
        (id.split(separator: "/").last.map(String.init) ?? id).replacingOccurrences(of: "_", with: " ")
    }

    /// Path of the IANA zone.tab: bundled copy first, then the system's.
    static var zoneTabPath: String {
        Bundle.main.path(forResource: "zone", ofType: "tab") ?? "/usr/share/zoneinfo/zone.tab"
    }

    static func load(path: String = zoneTabPath, locale: Locale = .current) -> [Country] {
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { return [] }
        var zonesByCountry: [String: [String]] = [:]
        var order: [String] = []
        for line in text.split(separator: "\n") where !line.hasPrefix("#") {
            let f = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard f.count >= 3 else { continue }
            let code = String(f[0]), id = String(f[2])
            guard TimeZone(identifier: id) != nil else { continue }
            if zonesByCountry[code] == nil { order.append(code) }
            zonesByCountry[code, default: []].append(id)
        }

        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let year = utc.component(.year, from: Date())
        let samples = (1...12).compactMap { utc.date(from: DateComponents(year: year, month: $0, day: 15)) }

        return order.map { code -> Country in
            let ids = zonesByCountry[code]!
            // Merge zones whose offsets are identical every month of the year.
            var groups: [[Int]: [String]] = [:]
            var groupOrder: [[Int]] = []
            for id in ids {
                let tz = TimeZone(identifier: id)!
                let key = samples.map { tz.secondsFromGMT(for: $0) }
                if groups[key] == nil { groupOrder.append(key) }
                groups[key, default: []].append(id)
            }
            let options = groupOrder.map { key -> (ZoneOption, [Int]) in
                let members = groups[key]!
                let rep = preferred.first(where: members.contains) ?? members[0]
                let city = cityName(rep)
                let label = regionNames[rep].map { "\($0) · \(city)" } ?? city
                return (ZoneOption(id: rep, members: members, label: label), key)
            }
            .sorted { a, b in a.1.first! != b.1.first! ? a.1.first! > b.1.first! : a.1.max()! > b.1.max()! }
            .map(\.0)

            let def = preferred.first(where: ids.contains).flatMap { p in options.first { $0.members.contains(p) }?.id }
                ?? options.first { $0.members.contains(ids[0]) }!.id
            let name = locale.localizedString(forRegionCode: code) ?? code
            return Country(code: code, name: name, flag: flag(code), options: options,
                           defaultZone: def, aliases: aliasTable[code] ?? [])
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Search by country name, ISO code, alias or city. City matches pick that city's zone.
    static func search(_ query: String, in list: [Country] = countries) -> [SearchResult] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        func summary(_ c: Country) -> String {
            c.options.count == 1 ? c.options[0].label : "\(c.options.count) time zones"
        }
        if q.isEmpty { return list.map { SearchResult(country: $0, zone: $0.defaultZone, subtitle: summary($0)) } }

        var exact: [SearchResult] = [], strong: [SearchResult] = [], weak: [SearchResult] = [], cities: [SearchResult] = []
        for c in list {
            let name = c.name.lowercased()
            if name == q || c.code.lowercased() == q || c.aliases.contains(q) {
                exact.append(SearchResult(country: c, zone: c.defaultZone, subtitle: summary(c)))
            } else if name.hasPrefix(q) || c.aliases.contains(where: { $0.hasPrefix(q) }) {
                strong.append(SearchResult(country: c, zone: c.defaultZone, subtitle: summary(c)))
            } else if name.contains(q) {
                weak.append(SearchResult(country: c, zone: c.defaultZone, subtitle: summary(c)))
            } else {
                for o in c.options {
                    if let hit = o.members.first(where: { cityName($0).lowercased().contains(q) }) {
                        let sub = cityName(hit) == cityName(o.id) ? o.label : "\(cityName(hit)) → \(o.label)"
                        cities.append(SearchResult(country: c, zone: o.id, subtitle: sub))
                        break
                    }
                }
            }
        }
        return exact + strong + weak + cities
    }
}

enum Places {
    static let maxCount = 10
    static let defaults = [
        Place(country: "IN", zone: "Asia/Kolkata"),
        Place(country: "GB", zone: "Europe/London"),
        Place(country: "US", zone: "America/New_York"),
    ]

    static func load(_ d: UserDefaults = .standard) -> [Place] {
        if let data = d.data(forKey: "places"),
           let saved = try? JSONDecoder().decode([Place].self, from: data) {
            let valid = saved.filter { TimeZone(identifier: $0.zone) != nil }
            if !valid.isEmpty { return Array(valid.prefix(maxCount)) }
        }
        // Migrate the US zone picked in the first version.
        var places = defaults
        let oldUS = ["America/New_York", "America/Chicago", "America/Denver", "America/Phoenix", "America/Los_Angeles"]
        let i = d.integer(forKey: "zone.us")
        if i > 0 && i < oldUS.count { places[2].zone = oldUS[i] }
        return places
    }

    static func save(_ places: [Place], _ d: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(places) { d.set(data, forKey: "places") }
    }
}

/// The file written by Export Settings… and read by Import Settings….
struct SettingsFile: Codable, Equatable {
    var app = "TimeWarp"
    var version = 1
    var places: [Place]
    var weekStart: Int?           // 0 = system default, 1...7 = Sunday...Saturday

    enum ImportError: LocalizedError {
        case notTimeWarp, noValidCountries, unreadable(String)
        var errorDescription: String? {
            switch self {
            case .notTimeWarp: return "This file isn't a TimeWarp settings file."
            case .noValidCountries: return "The file doesn't contain any valid countries or time zones."
            case .unreadable(let why): return "The file couldn't be read: \(why)"
            }
        }
    }

    func encoded() throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try e.encode(self)
    }

    /// Parses and validates a settings file. Invalid entries are dropped; the list is capped at Places.maxCount.
    /// Returns the cleaned settings and how many entries were skipped.
    static func decode(_ data: Data) throws -> (settings: SettingsFile, skipped: Int) {
        let raw: SettingsFile
        do { raw = try JSONDecoder().decode(SettingsFile.self, from: data) }
        catch { throw ImportError.unreadable("not valid TimeWarp JSON") }
        guard raw.app == "TimeWarp" || raw.app == "TimeCal" else { throw ImportError.notTimeWarp }  // accept legacy TimeCal files
        var valid = raw.places.filter { TimeZone(identifier: $0.zone) != nil && !$0.country.isEmpty }
        var skipped = raw.places.count - valid.count
        if valid.count > Places.maxCount {
            skipped += valid.count - Places.maxCount
            valid = Array(valid.prefix(Places.maxCount))
        }
        guard !valid.isEmpty else { throw ImportError.noValidCountries }
        let ws = raw.weekStart.flatMap { (0...7).contains($0) ? $0 : nil }
        return (SettingsFile(places: valid, weekStart: ws), skipped)
    }
}
