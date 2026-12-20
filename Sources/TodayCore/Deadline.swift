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
            case .format: return "Check the deadline. Try “due Jan 10” or “due 2027-01-10 23:59 AoE”."
            case .multiple: return "Use one deadline per task."
            case .missingTitle: return "Include a task title before the deadline."
            }
        }
    }

    private static let months = ["january","february","march","april","may","june","july","august",
                                 "september","october","november","december"]
    private static let weekdays = ["sunday","monday","tuesday","wednesday","thursday","friday","saturday"]

    private static func parseDay(_ input: String, from base: String) throws -> String {
        guard let anchor = Day.date(base), let year = Int(base.prefix(4)) else { throw InputError.format }
        if Day.date(input) != nil { return input }
        if ["today","今天"].contains(input) { return base }
        if ["tomorrow","明天"].contains(input) { return Day.offset(base,1) }
        if input == "后天" { return Day.offset(base,2) }
        if input.hasPrefix("next "), let i = weekdays.firstIndex(of:String(input.dropFirst(5))) {
            let gap = (i + 1 - Day.calendar.component(.weekday,from:anchor) + 7) % 7
            return Day.offset(base,gap == 0 ? 7 : gap)
        }

        let parts = input.split(separator:" ").map(String.init)
        let month: Int, number: Int, explicit: Int?
        if let m = months.firstIndex(where:{ $0 == parts.first || String($0.prefix(3)) == parts.first }),
           (2...3).contains(parts.count), let d = Int(parts[1]), parts[1].count <= 2 {
            month = m + 1
            number = d
            explicit = parts.count == 3 ? Int(parts[2]) : nil
            if parts.count == 3 && (parts[2].count != 4 || explicit == nil) { throw InputError.format }
        } else if input.range(of:#"^([0-9]{4}年)?[0-9]{1,2}月[0-9]{1,2}日?$"#,options:.regularExpression) != nil {
            let values = input.split(whereSeparator:{ !$0.isNumber }).compactMap { Int($0) }
            explicit = values.count == 3 ? values[0] : nil
            month = values[values.count-2]
            number = values[values.count-1]
        } else { throw InputError.format }
        // A missing year means the next occurrence, including leap days.
        for y in (explicit ?? year)...(explicit ?? (year+8)) where (1...9999).contains(y) {
            let key = String(format:"%04d-%02d-%02d",y,month,number)
            if (explicit != nil || key >= base), Day.date(key) != nil { return key }
        }
        throw InputError.format
    }

    // Parse only an explicit deadline clause. Leave ordinary dates, meeting
    // times and phrases such as "due diligence" to the existing capture path.
    public static func extract(_ raw: String, today: String, localZone: TimeZone,
                               reference: Date?) throws -> (title: String, deadline: Deadline)? {
        guard !raw.hasPrefix("\\"), raw.localizedCaseInsensitiveContains("due") ||
              raw.contains("截止") || raw.contains("截至") else { return nil }
        let meeting = MeetingText(raw)
        let text = meeting.title
        let pattern = #"(?i)(?:^|\s)due\s+(?:by\s+)?(?=[0-9]|today\b|tomorrow\b|next\b|jan(?:uary)?\b|feb(?:ruary)?\b|mar(?:ch)?\b|apr(?:il)?\b|may\b|jun(?:e)?\b|jul(?:y)?\b|aug(?:ust)?\b|sep(?:tember)?\b|oct(?:ober)?\b|nov(?:ember)?\b|dec(?:ember)?\b|今天|明天|后天)|(?:截止|截至)(?:日期)?[：:]?\s*(?=[0-9]|今天|明天|后天)"#
        let title: String, tail: String
        if let r = text.range(of:pattern,options:.regularExpression) {
            title = String(text[..<r.lowerBound])
            tail = String(text[r.upperBound...])
            if tail.range(of:pattern,options:.regularExpression) != nil { throw InputError.multiple }
        } else if let r = text.range(of:#"(?i)(?:[0-9]{4}-[0-9]{2}-[0-9]{2}|(?:[0-9]{4}年)?[0-9]{1,2}月[0-9]{1,2}日?|今天|明天|后天)\s*(?:(?:[0-9]{1,2}:[0-9]{2})\s*)?(?:aoe\s*)?截止$"#,options:.regularExpression) {
            title = String(text[..<r.lowerBound])
            tail = String(text[r].dropLast(2))
        } else { return nil }
        let clean = meeting.attachingLinks(to:title.trimmingCharacters(in:.whitespaces))
        guard !clean.isEmpty else { throw InputError.missingTitle }
        var words = tail.lowercased().replacingOccurrences(of:",",with:" ")
            .replacingOccurrences(of:#"(\d)\s+(am|pm)\b"#,with:"$1$2",options:.regularExpression)
            .replacingOccurrences(of:#"(?<=日)(?=\d{1,2}:)"#,with:" ",options:.regularExpression)
            .replacingOccurrences(of:#"(?<=[0-9日])aoe\b"#,with:" aoe",options:.regularExpression)
            .split(whereSeparator:\.isWhitespace).map(String.init)
        let aoe = words.last == "aoe"
        if aoe { words.removeLast() }
        var time: String?
        if let last = words.last, let clock = Capture.clock(last) {
            time = clock
            words.removeLast()
            if words.last == "at" { words.removeLast() }
        }
        let base = aoe ? (reference.map { Moment.dayKey($0,in:anywhere) } ?? today) : today
        let day = try parseDay(words.joined(separator:" "),from:base)
        let result = try Deadline(day:day,time:time,aoe:aoe)
        if let time { _ = try Moment.resolve(day:day,time:time,in:aoe ? anywhere : localZone) }
        return (clean,result)
    }
}
