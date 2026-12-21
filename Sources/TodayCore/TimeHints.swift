import Foundation

public struct Moment: Equatable {
    public let start: Date
    public let zone: TimeZone
    public let day: String
    public let time: String
    public let label: String

    public enum Problem: LocalizedError {
        case invalid, skipped, repeated
        public var errorDescription: String? {
            switch self {
            case .invalid: return "Check the date and time."
            case .skipped: return "The clocks jump over this time. Choose another time."
            case .repeated: return "The clocks repeat this time. Specify the instant in UTC."
            }
        }
    }

    private static func calendar(_ zone: TimeZone) -> Calendar {
        var cal = Calendar(identifier:.gregorian)
        cal.timeZone = zone
        return cal
    }

    static func dayKey(_ date: Date, in zone: TimeZone) -> String {
        let c = calendar(zone).dateComponents([.year,.month,.day], from:date)
        return String(format:"%04d-%02d-%02d",c.year!,c.month!,c.day!)
    }

    init(_ instant: Date, in zone: TimeZone) {
        self.start = instant
        self.zone = zone
        self.day = Self.dayKey(instant,in:zone)
        let cal = Self.calendar(zone)
        let c = cal.dateComponents([.hour,.minute],from:instant)
        time = String(format:"%02d:%02d",c.hour!,c.minute!)
        let place = zone == Deadline.anywhere ? "AoE" : zone.identifier == "GMT" ? "UTC" :
            String(zone.identifier.split(separator:"/").last ?? "").replacingOccurrences(of:"_",with:" ")
        let f = DateFormatter()
        f.locale = Locale(identifier:"en_US_POSIX")
        f.calendar = cal
        f.timeZone = zone
        f.dateFormat = "MMM d"
        label = "\(f.string(from:instant)) · \(time) \(place)"
    }

    // Try the offsets on either side of the requested civil date. A gap has
    // no matching instant, and a fold has two. Never normalize either silently.
    public static func resolve(day: String, time: String, in zone: TimeZone) throws -> Moment {
        guard let date = Day.date(day), let t = Day.time(time) else { throw Problem.invalid }
        var parts = Day.calendar.dateComponents([.year,.month,.day],from:date)
        parts.hour = Int(t.prefix(2))
        parts.minute = Int(t.suffix(2))
        guard let wall = calendar(TimeZone(secondsFromGMT:0)!).date(from:parts) else { throw Problem.invalid }
        let offsets = Set([-86400.0, 0, 86400.0].map { zone.secondsFromGMT(for:wall.addingTimeInterval($0)) })
        let matches = offsets.compactMap { offset -> Date? in
            let instant = wall.addingTimeInterval(-Double(offset))
            return zone.secondsFromGMT(for:instant) == offset ? instant : nil
        }
        guard let instant = matches.first else { throw Problem.skipped }
        guard matches.count == 1 else { throw Problem.repeated }
        return Moment(instant,in:zone)
    }
}

public struct Capture {
    public private(set) var day: String
    public private(set) var entry: Entry
    public private(set) var moment: Moment?
    public private(set) var preview: String?
    public private(set) var issue: String?
    // A nested checklist stays on its parent's page. Freeze a relative date
    // in the source zone so reopening it tomorrow won't shift the event.
    public private(set) var datedText: String?

    public private(set) var withoutDeadline: String?
    private static let zones = [
        "uk":"Europe/London", "london":"Europe/London", "英国时间":"Europe/London", "伦敦时间":"Europe/London",
        "et":"America/New_York", "eastern":"America/New_York", "new york":"America/New_York", "美东时间":"America/New_York",
        "newyork":"America/New_York", "nyc":"America/New_York", "纽约时间":"America/New_York",
        "pt":"America/Los_Angeles", "pacific":"America/Los_Angeles", "美西时间":"America/Los_Angeles",
        "ct":"America/Chicago", "central":"America/Chicago", "mt":"America/Denver", "mountain":"America/Denver",
        "beijing":"Asia/Shanghai", "北京时间":"Asia/Shanghai", "中国时间":"Asia/Shanghai", "china":"Asia/Shanghai",
        "tokyo":"Asia/Tokyo", "japan":"Asia/Tokyo", "hong kong":"Asia/Hong_Kong", "singapore":"Asia/Singapore",
        "utc":"GMT", "gmt":"GMT", "aoe":Deadline.anywhere.identifier
    ]
    private static let identifiers = Dictionary(uniqueKeysWithValues:TimeZone.knownTimeZoneIdentifiers.map { ($0.lowercased(),$0) })

    private static func zone(_ name: String) -> TimeZone? {
        var key = name.lowercased()
        if key.hasSuffix(" time") { key.removeLast(5) }
        if let id = zones[key] { return TimeZone(identifier:id) }
        guard key.contains("/"), key.first?.isLetter == true, !key.contains(" ") else { return nil }
        return TimeZone(identifier:identifiers[key] ?? name)
    }

    private static func looksLikeZone(_ name: String) -> Bool {
        let key = name.lowercased()
        return ["cst","ist","bst","pst","est","edt","cdt","mdt","mst","pdt","cet","cest"].contains(key)
            || key.hasSuffix("时间") || key.hasSuffix(" time")
            || (key.first?.isLetter == true && key.contains("/") && !key.contains("://"))
    }

    // In "12/22下午一点半开会（NewYork Time）" the zone follows the
    // title. Leave ordinary parentheticals such as "(room 2)" untouched.
    private static func takeZoneSuffix(_ text: inout String) -> (suffix: String, zone: TimeZone?) {
        let pattern = #"(?i)(?:[(（][^()（）]+[)）]|(?<![a-z])new\s*york\s+time|纽约时间)$"#
        guard let r = text.range(of:pattern,options:.regularExpression) else { return ("",nil) }
        let name = text[r].trimmingCharacters(in:CharacterSet(charactersIn:"()（）"))
            .split(whereSeparator:\.isWhitespace).joined(separator:" ")
        let shortNames = ["et","pt","ct","mt","utc","gmt","nyc","newyork","new york","uk"]
        guard looksLikeZone(name) || shortNames.contains(name.lowercased()) else { return ("",nil) }
        let head = text[..<r.lowerBound].trimmingCharacters(in:.whitespaces)
        let suffix = String(text.dropFirst(head.count))
        text = head
        return (suffix,zone(name))
    }

    static func clock(_ word: String) -> String? {
        if word == "noon" { return "12:00" }
        if let t = Day.time(word) { return t }
        guard word.hasSuffix("am") || word.hasSuffix("pm") else { return nil }
        let hour = String(word.dropLast(2))
        guard let t = Day.time(hour.contains(":") ? hour : hour + ":00"),
              let h = Int(t.prefix(2)), (1...12).contains(h) else { return nil }
        return String(format:"%02d",h % 12 + (word.hasSuffix("pm") ? 12 : 0)) + t.dropFirst(2)
    }

    // A zone may touch the clock or appear as a final annotation after the title.
    public init?(_ raw: String, on page: String, today: String, localZone: TimeZone = .current, reference: Date? = nil,
                 parseDeadline: Bool = true) {
        let original = raw.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !original.isEmpty, !original.contains(where:\.isNewline) else { return nil }
        self.day = page
        self.entry = Entry(original)
        if original.hasPrefix("\\") && original.count > 1 {
            entry.title = String(original.dropFirst())
            return
        }
        if parseDeadline {
            do {
                if let input = try Deadline.extract(original,today:today,localZone:localZone,reference:reference),
                   let capture = Capture(input.title,on:page,today:today,localZone:localZone,
                                         reference:reference,parseDeadline:false) {
                    self = capture
                    withoutDeadline = input.title
                    entry.deadline = input.deadline
                    return
                }
            } catch { issue = error.localizedDescription; return }
        }
        let meeting = MeetingText(original)
        var schedule = meeting.title
        let (annotation,annotatedZone) = Self.takeZoneSuffix(&schedule)
        var unknownZone = !annotation.isEmpty && annotatedZone == nil
        let normalized: String
        do { normalized = try DatePhrase.clocks(DatePhrase.normalizeAoE(schedule)) }
        catch { issue = error.localizedDescription; return }
        let spaced = DatePhrase.separateChineseDay(normalized
            // Chinese clocks can run straight into "ET" and then the title.
            .replacingOccurrences(of:#"(?i)([0-9]{1,2}:[0-9]{2}|[0-9][ap]m)\s*(ET|PT|MT|CT|UTC|GMT)(?=\p{Han}|\s|$)"#,with:"$1 $2 ",options:.regularExpression)
            .replacingOccurrences(of:#"(英国时间|伦敦时间|美东时间|纽约时间|美西时间|北京时间|中国时间)"#,with:" $1 ",options:.regularExpression)
            .replacingOccurrences(of:#"(?i)\b(time|aoe)\s+at\s+(?=\d|noon\b)"#,with:"$1 ",options:.regularExpression)
        )
        var words = spaced.split(whereSeparator:\.isWhitespace).map(String.init)
        var source: TimeZone?
        var clock: String?
        let lower = words.map { $0.lowercased() }
        let clocks = lower.indices.filter { i in
            guard Self.clock(lower[i]) != nil else { return false }
            if lower[i] != "noon" { return true }
            if i > 0 && ["around","before","after","until","high"].contains(lower[i-1]) { return false }
            return i == lower.count-1 || (i > 0 && lower[i-1] == "at") ||
                (i+1 < lower.count && (Self.zones[lower[i+1]] != nil || DatePhrase.looksLikeDay(lower[i+1])))
        }
        if let i = clocks.last, words.count > 1 || !meeting.links.isEmpty {
            var range = i..<(i+1)
            // Recognize a zone either before or after the clock, longest spelling first.
            for count in [3,2,1] {
                for candidate in [(i-count)..<i, (i+1)..<(i+1+count)] where candidate.lowerBound >= 0 && candidate.upperBound <= lower.count {
                    if let found = Self.zone(words[candidate].joined(separator:" ")) {
                        source = found
                        range = min(i,candidate.lowerBound)..<max(i+1,candidate.upperBound)
                        break
                    }
                }
                if source != nil { break }
            }
            if let annotatedZone {
                if let source, source != annotatedZone {
                    issue = "Choose one time zone for this task."
                    return
                }
                source = annotatedZone
            }
            if source == nil {
                for n in [i-1,i+1] where lower.indices.contains(n) {
                    let name = lower[n]
                    if Self.looksLikeZone(name) || name == "time"
                        || (n > i && lower.indices.contains(n+1) && lower[n+1] == "time") {
                        unknownZone = true
                    }
                }
            }
            var trailing = Array(words[range.upperBound...])
            let base = source.flatMap { z in reference.map { Moment.dayKey($0,in:z) } } ?? today
            let dateAfter: String?
            do { dateAfter = try DatePhrase.takeDay(&trailing,from:base,allowEmpty:true,withClock:true) }
            catch { issue = "Check the date."; return }
            if range.lowerBound > 0 && lower[range.lowerBound-1] == "at" {
                range = (range.lowerBound-1)..<range.upperBound
            }
            var before = Array(words[..<range.lowerBound])
            let dateBefore: String?
            do { dateBefore = try DatePhrase.takeDay(&before,from:base,allowEmpty:true,withClock:true) }
            catch { issue = "Check the date."; return }
            if source != nil || trailing.isEmpty || before.isEmpty || clocks.count == 1 {
                guard clocks.count == 1, dateAfter == nil || dateBefore == nil else {
                    issue = "Use one date and time per task, or start with \\ for plain text."
                    return
                }
                if (before + trailing).contains(where:{ $0.range(of:#"^\d{4}-\d\d-\d\d$"#,options:.regularExpression) != nil }) {
                    issue = "Check the date."
                    return
                }
                if (before + trailing).contains(where:{ token in
                    let key = token.lowercased()
                    if key == "aoe" { return true }
                    guard source != nil else { return false }
                    return ["et","pt","mt","ct","utc","gmt"].contains(key) ||
                           (Self.identifiers[key] != nil && key.contains("/"))
                }) {
                    issue = "Choose one time zone for this task."
                    return
                }
                day = dateBefore ?? dateAfter ?? (page == today ? base : page)
                if day != Day.later && (dateBefore != nil || dateAfter != nil || day != page || source == Deadline.anywhere) {
                    let dated = (before + trailing + [day] + Array(words[range])).joined(separator:" ")
                    datedText = meeting.attachingLinks(to:dated + annotation)
                }
                words = before + trailing
                clock = Self.clock(lower[i])
            }
        }
        guard let clock else {
            var plain = DatePhrase.separateChineseDay(meeting.title).split(whereSeparator:\.isWhitespace).map(String.init)
            do {
                if let value = try DatePhrase.takeDay(&plain,from:today,allowEmpty:!meeting.links.isEmpty) {
                    day = value
                } else if let (value,rest) = try DatePhrase.leadingChineseDay(meeting.title,from:today) {
                    day = value
                    plain = [rest]
                } else { return }
            } catch { issue = "Check the date."; return }
            entry.title = meeting.attachingLinks(to:plain.joined(separator:" "))
            return
        }
        let title = meeting.attachingLinks(to:words.joined(separator:" ") + (annotatedZone == nil ? annotation : ""))
        if title.isEmpty { issue = "Include a task title." }
        entry = Entry(title,time:clock)
        if day == Day.later {
            if source != nil { issue = "Choose a date to convert a time zone." }
            return
        }
        do {
            let origin = try Moment.resolve(day:day,time:clock,in:source ?? localZone)
            let local = Moment(origin.start,in:localZone)
            if let source { preview = source == localZone ? local.label : origin.label + "  →  " + local.label }
            else if unknownZone { preview = "Unrecognized zone · Using local time · " + local.label }
            day = local.day
            entry.time = local.time
            moment = local
        } catch { issue = error.localizedDescription }
    }
}
