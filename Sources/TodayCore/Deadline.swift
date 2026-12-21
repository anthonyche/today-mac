import Foundation

/// Independent of the planning page and Calendar appointments. A local date
/// follows the Mac's clock. AoE always uses the fixed UTC−12 offset.
public struct Deadline: Equatable {
    public let day: String
    public let time: String?
    public let aoe: Bool
    public static let anywhere = TimeZone(secondsFromGMT:-12 * 3600)!

    public init(day: String, time: String? = nil, aoe: Bool = false) throws {
        guard Day.date(day) != nil else { throw Moment.Problem.invalid }
        if let time {
            guard let clock = Day.time(time) else { throw Moment.Problem.invalid }
            self.time = clock
        } else { self.time = nil }
        self.day = day
        self.aoe = aoe
    }

    var token: String {
        day + (time.map { "T" + $0 } ?? "") + (aoe ? "@AoE" : "")
    }

    init?(token: String) {
        let aoe = token.hasSuffix("@AoE")
        let parts = token.dropLast(aoe ? 4 : 0).split(separator:"T",omittingEmptySubsequences:false)
        guard !parts.isEmpty, parts.count <= 2,
              let value = try? Deadline(day:String(parts[0]),time:parts.count == 2 ? String(parts[1]) : nil,aoe:aoe),
              value.token == token else { return nil }
        self = value
    }

    public enum Tone { case quiet, near, late }

    public struct Status {
        public let localDay: String
        public let localTime: String?
        public let cutoff: Date
        public let days: Int
        public let tone: Tone
        public let label: String
        public let detail: String
    }

    public func status(at now: Date, in zone: TimeZone) throws -> Status {
        let source = aoe ? Self.anywhere : zone
        let cutoff: Date
        let display: Moment
        if let time {
            cutoff = try Moment.resolve(day:day,time:time,in:source).start
            display = Moment(cutoff,in:zone)
        } else {
            // Date-only deadlines include the entire day, even on DST transitions.
            var cal = Calendar(identifier:.gregorian)
            cal.timeZone = source
            let noon = try Moment.resolve(day:day,time:"12:00",in:source)
            guard let interval = cal.dateInterval(of:.day,for:noon.start) else { throw Moment.Problem.invalid }
            cutoff = interval.end
            display = Moment(cutoff.addingTimeInterval(-1),in:zone)
        }
        let localToday = Moment.dayKey(now,in:zone)
        guard let a = Day.date(localToday), let b = Day.date(display.day),
              let n = Day.calendar.dateComponents([.day],from:a,to:b).day else { throw Moment.Problem.invalid }
        let late = now >= cutoff
        let when = String(display.label.prefix { $0 != "·" }).trimmingCharacters(in:.whitespaces)
        let clock = (aoe || time != nil) ? display.time : nil
        let suffix = clock.map { " · " + $0 } ?? ""
        let label: String
        if late && n >= 0 { label = "Overdue" + suffix }
        else if n < 0 { label = when + " · \(-n) " + (n == -1 ? "day" : "days") + " overdue" }
        else if n == 0 { label = "Due today" + suffix }
        else if n == 1 { label = "Due tomorrow" + suffix }
        else { label = when + suffix + " · \(n) days left" }
        let original = day + (time.map { " " + $0 } ?? " end of day") + (aoe ? " AoE" : " local")
        let detail = aoe ? original + "  →  " + display.label : original
        return Status(localDay:display.day,localTime:clock,cutoff:cutoff,days:n,
                      tone:late ? .late : n <= 3 ? .near : .quiet,label:label,detail:detail)
    }

    public enum InputError: LocalizedError {
        case format, multiple, missingTitle
        public var errorDescription: String? {
            switch self {
            case .format: return "Check the deadline. Use “due Friday” or “due Jan 10 23:59 AoE”. Start with \\ for plain text."
            case .multiple: return "Use one deadline per task."
            case .missingTitle: return "Include a task title before the deadline."
            }
        }
    }

    // Only terminal date clauses. "Due diligence", "due to rain" and
    // "by email" must remain ordinary titles.
    private static let marker = try! NSRegularExpression(pattern:
        #"(?i)(?:^|\s)(due|deadline|ddl|by)(?:\s*[:：]\s*|\s+)|(?:截至|截止)(?:日期|时间)?(?:到|于)?[：:]?\s*(?=.)"#)
    private static let suffix = try! NSRegularExpression(pattern:
        #"(?i)(?:[0-9]{4}-[0-9]{2}-[0-9]{2}|"# + DatePhrase.cnDay +
        #")\s*(?:aoe\s*)?(?:(?:[0-9]{1,2}:[0-9]{2}|[0-9]{1,2}(?::[0-9]{2})?\s*[ap]m)\s*)?(?:aoe\s*)?(?:截止|截至)[。.]?$"#)

    private static let beforeClock = try! NSRegularExpression(pattern:
        "(?:" + DatePhrase.cnDay + #")?\s*(?:[0-9]{1,2}:[0-9]{2})\s*(?:之)?前"#)
    private static func normalizeTail(_ tail: String) -> String {
        let text = DatePhrase.normalizeAoE(tail).replacingOccurrences(
            of:#"(?i)\b(?:the\s+)?end\s+of\s+(?:the\s+)?day\b"#,with:"eod",options:.regularExpression)
        // Resolve relative dates in AoE even when the zone precedes the clock.
        var words = text.split(whereSeparator:\.isWhitespace)
        guard let i = words.firstIndex(of:"AoE"), i+1 < words.count else { return text }
        words.append(words.remove(at:i))
        return words.joined(separator:" ")
    }

    private static func parse(_ tail: String, today: String, localZone: TimeZone,
                              reference: Date?) throws -> Deadline {
        let normalized = try DatePhrase.clocks(tail)
        var parts = DatePhrase.separateChineseDay(normalized).split(whereSeparator:\.isWhitespace)
            .map { DatePhrase.clean(String($0)) }
        let aoe = parts.last == "aoe"
        if aoe { parts.removeLast() }
        if parts.first == "by" || parts.first == "on" || parts.first == "at" { parts.removeFirst() }
        let base = aoe ? (reference.map { Moment.dayKey($0,in:anywhere) } ?? today) : today
        let endOfDay = parts.last == "eod" || parts.first == "eod" || parts == ["tonight"]
        if endOfDay {
            if parts.first == "eod" { parts.removeFirst() } else { parts.removeLast() }
        }

        var time: String?
        if let last = parts.last, let t = Capture.clock(last) {
            parts.removeLast()
            time = t
            if parts.last == "at" || parts.last == "by" { parts.removeLast() }
        } else if let first = parts.first, let t = Capture.clock(first) {
            parts.removeFirst()
            time = t
        }
        if parts.first == "on" { parts.removeFirst() }
        guard !endOfDay || time == nil else { throw InputError.format }
        let day: String
        if parts.isEmpty && (endOfDay || time != nil) { day = base }
        else if let value = try DatePhrase.resolve(parts.joined(separator:" "),from:base) { day = value }
        else { throw InputError.format }
        let result = try Deadline(day:day,time:time,aoe:aoe)
        if let time { _ = try Moment.resolve(day:day,time:time,in:aoe ? anywhere : localZone) }
        return result
    }

    public static func extract(_ raw: String, today: String, localZone: TimeZone,
                               reference: Date?) throws -> (title: String, deadline: Deadline)? {
        guard !raw.hasPrefix("\\"), raw.range(of:#"(?i)\b(?:due|ddl|deadline|by)\b|截止|截至"#,
                                               options:.regularExpression) != nil || raw.contains("前") else { return nil }
        let meeting = MeetingText(raw)
        let text = meeting.title
        func finish(_ title: String, _ deadline: Deadline) throws -> (String, Deadline) {
            let clean = meeting.attachingLinks(to:title.trimmingCharacters(in:.whitespaces))
            guard !clean.isEmpty else { throw InputError.missingTitle }
            return (clean,deadline)
        }
        let matches = marker.matches(in:text,range:NSRange(text.startIndex...,in:text))
        for (i,match) in matches.enumerated() {
            guard let r = Range(match.range,in:text) else { continue }
            let cue = Range(match.range(at:1),in:text).map { text[$0].lowercased() }
            let by = cue == "by"
            if cue == "deadline", !text[r].contains(":"), !text[r].contains("："),
               let word = text[..<r.lowerBound].split(whereSeparator:\.isWhitespace).last,
               ["the","a","my","our","that","your","new"].contains(word.lowercased()) { continue }
            let tail = normalizeTail(String(text[r.upperBound...]))
            var words = try DatePhrase.clocks(tail).split(whereSeparator:\.isWhitespace).map { DatePhrase.clean(String($0)) }
            if words.first == "by" || words.first == "on" || words.first == "at" { words.removeFirst() }
            guard let first = words.first else { continue }
            let startsWithClock = Capture.clock(first) != nil
            let end = ["eod","tonight"].contains(first)
            guard startsWithClock || end || DatePhrase.looksLikeDay(first) else { continue }
            if ["the","day"].contains(first) && !words.contains("tomorrow") { continue }
            if first == "in" && !words.contains(where:{ ["days","day","weeks","week"].contains($0) }) { continue }
            if by && !startsWithClock && !end && !DatePhrase.startsNamedDate(words) { continue }
            if matches.dropFirst(i+1).contains(where: { item in
                guard let key = Range(item.range(at:1),in:text) else { return true }
                return text[key].lowercased() != "by"
            }) { throw InputError.multiple }
            var title = String(text[..<r.lowerBound])
            var dateText = tail
            // "Friday by 5pm" and "by 5pm Friday" describe the same cutoff.
            if by && (startsWithClock || end) {
                let aoe = words.last == "aoe"
                if aoe { words.removeLast() }
                if words.count == 1 {
                    let base = aoe ? (reference.map { Moment.dayKey($0,in:anywhere) } ?? today) : today
                    var before = title.split(whereSeparator:\.isWhitespace).map(String.init)
                    if let day = try DatePhrase.takeDay(&before,from:base,allowEmpty:true),
                       day != Day.later, !before.isEmpty {
                        dateText = day + " " + tail
                        title = before.joined(separator:" ")
                    }
                }
            }
            return try finish(title,parse(dateText,today:today,localZone:localZone,reference:reference))
        }

        if text.contains("前") {
            let normalized = try DatePhrase.clocks(text)
            if let match = beforeClock.firstMatch(in:normalized,range:NSRange(normalized.startIndex...,in:normalized)),
               let r = Range(match.range,in:normalized) {
                let head = normalized[..<r.lowerBound].trimmingCharacters(in:.whitespaces)
                let rest = normalized[r.upperBound...].trimmingCharacters(in:.whitespaces)
                if head.isEmpty || rest.isEmpty {
                    let tail = String(normalized[r].dropLast(normalized[r].hasSuffix("之前") ? 2 : 1))
                    return try finish(head + rest,parse(tail,today:today,localZone:localZone,reference:reference))
                }
            }
        }
        if text.hasSuffix("截止") || text.hasSuffix("截至") || text.hasSuffix("截止。") || text.hasSuffix("截止.") {
            let normalized = try DatePhrase.clocks(DatePhrase.normalizeAoE(text))
            if let match = suffix.firstMatch(in:normalized,range:NSRange(normalized.startIndex...,in:normalized)),
               let r = Range(match.range,in:normalized) {
                let tail = String(normalized[r].trimmingCharacters(in:CharacterSet(charactersIn:".。")).dropLast(2))
                return try finish(String(normalized[..<r.lowerBound]),
                                  parse(normalizeTail(tail),today:today,localZone:localZone,reference:reference))
            }
        }
        return nil
    }
}
