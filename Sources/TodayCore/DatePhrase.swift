import Foundation

/// A shared, deliberately small grammar for the day of work and the due date.
/// Resolve civil dates from the caller's day in the source time zone.
enum DatePhrase {
    private static let weekdays: [String:Int] = {
        let groups = [["mon","monday"],["tue","tues","tuesday"],["wed","weds","wednesday"],
                      ["thu","thur","thurs","thursday"],["fri","friday"],["sat","saturday"],["sun","sunday"]]
        var map = [String:Int]()
        for (i,group) in groups.enumerated() { for name in group { map[name] = i } }
        return map
    }()
    private static let months: [String:Int] = {
        let names = ["january","february","march","april","may","june","july","august",
                     "september","october","november","december"]
        var map = ["sept":9]
        for (i,name) in names.enumerated() {
            map[name] = i+1
            map[String(name.prefix(3))] = i+1
        }
        return map
    }()
    private static let shifts = ["today":0,"今天":0,"tomorrow":1,"tmr":1,"tmrw":1,"明天":1,
                                 "day after tomorrow":2,"the day after tomorrow":2,"后天":2]
    private static let cnWeek = ["一":0,"二":1,"三":2,"四":3,"五":4,"六":5,"日":6,"天":6]
    private static let numbers = ["一":1,"二":2,"两":2,"三":3,"四":4,"五":5,"六":6,"七":7,"八":8,
                                  "九":9,"十":10,"十一":11,"十二":12]
    private static let cnNumber = #"(?:[0-9]{1,2}|十[一二]?|[一二两三四五六七八九])"#
    static let cnDay = #"(?:今天|明天|后天|[本这下]?(?:周|星期|礼拜)[一二三四五六日天]|(?:[0-9]{4}年)?[0-9]{1,2}月[0-9]{1,2}[日号]?|"# + cnNumber + #"(?:天|周)后)"#
    private static let cnClock = try! NSRegularExpression(pattern:
        #"(凌晨|早上|上午|中午|下午|傍晚|晚上)\s*("# + cnNumber + #")(?:[点时](半|[0-9]{1,2}分?)?|[:：]([0-9]{2}))"#)
    private static let cnSuffix = try! NSRegularExpression(pattern:"(" + cnDay + #")(?=\s|[0-9]{1,2}[:：]|$)"#)

    static func clean(_ word: String) -> String {
        word.lowercased().trimmingCharacters(in:CharacterSet(charactersIn:",.，。"))
    }

    // Share the same zone spellings for appointment clocks and due dates.
    // Only normalize parsing candidates. Plain and escaped titles stay literal.
    private static let aoeName = #"(?:aoe(?:\s+time|\s*时间)?|anywhere\s+on\s+earth)"#
    private static let aoeToken = try! NSRegularExpression(pattern:
        #"(?i)(?:[(（]\s*"# + aoeName + #"\s*[)）]|(?<![a-z_/])"# + aoeName +
        #")[.,，。]?(?=$|\s|截止|截至|[0-9]{1,2}:)"#)

    static func normalizeAoE(_ text: String) -> String {
        guard text.localizedCaseInsensitiveContains("aoe") || text.localizedCaseInsensitiveContains("anywhere")
            else { return text }
        return aoeToken.stringByReplacingMatches(in:text,range:NSRange(text.startIndex...,in:text),
                                                  withTemplate:" AoE ")
    }

    static func startsNamedDate(_ words: [String]) -> Bool {
        guard let first = words.first else { return false }
        if ["next","this"].contains(first) { return words.count > 1 && weekdays[words[1]] != nil }
        if months[first] != nil { return words.dropFirst().first?.first?.isNumber == true }
        if first.first?.isNumber == true, first.allSatisfy(\.isASCII),
           first.range(of:#"^[0-9]+(st|nd|rd|th)?$"#,options:.regularExpression) != nil {
            return words.count > 1 && months[words[1]] != nil
        }
        return looksLikeDay(first)
    }

    static func looksLikeDay(_ token: String) -> Bool {
        let first = clean(token)
        return weekdays[first] != nil || shifts[first] != nil || months[first] != nil ||
            first.first?.isNumber == true || ["next","this","in","day","the","on"].contains(first) ||
            (!first.isEmpty && first.first?.isASCII == false &&
             first.range(of:"^" + cnDay,options:.regularExpression) != nil)
    }

    // Keep ordinary prose intact. Normalize only named meridiems and explicit clocks.
    static func clocks(_ text: String) throws -> String {
        var s = text
        if s.contains("中午") {
            s = s.replacingOccurrences(of:#"中午(?=\s*(?:前|截止|截至|$))"#,with:" 12:00 ",options:.regularExpression)
        }
        if s.contains("：") {
            s = s.replacingOccurrences(of:#"(?<=\d)：(?=\d{2})"#,with:":",options:.regularExpression)
        }
        s = s.replacingOccurrences(of:#"(?i)(\d)\s*([ap])\.?m\.?(?=$|[\s,，])"#,with:"$1$2m",options:.regularExpression)
        let ns = s as NSString
        for match in cnClock.matches(in:s,range:NSRange(location:0,length:ns.length)).reversed() {
            func part(_ i: Int) -> String {
                let r = match.range(at:i)
                return r.location == NSNotFound ? "" : ns.substring(with:r)
            }
            let period = part(1), n = part(2), m = part(3) + part(4)
            guard var h = Int(n) ?? numbers[n], (0...12).contains(h),
                  let minute = m.isEmpty ? 0 : m == "半" ? 30 : Int(m.replacingOccurrences(of:"分",with:"")),
                  (0...59).contains(minute) else { throw Moment.Problem.invalid }
            if ["下午","傍晚","晚上"].contains(period) {
                guard h != 0 && (h != 12 || period == "下午") else { throw Moment.Problem.invalid }
                h = h % 12 + 12
            }
            else if period == "中午" { if h < 6 { h += 12 } }
            else { h %= 12 }
            guard let range = Range(match.range,in:s) else { throw Moment.Problem.invalid }
            s.replaceSubrange(range,with:String(format:" %02d:%02d ",h,minute))
        }
        return s
    }

    static func separateChineseDay(_ s: String) -> String {
        guard s.contains(where:{ !$0.isASCII }) else { return s }
        return cnSuffix.stringByReplacingMatches(in:s,range:NSRange(s.startIndex...,in:s),withTemplate:" $1 ")
    }

    static func leadingChineseDay(_ s: String, from base: String) throws -> (String,String)? {
        guard s.first?.isASCII == false || s.first?.isNumber == true,
              let r = s.range(of:"^" + cnDay,options:.regularExpression) else { return nil }
        let rest = s[r.upperBound...].trimmingCharacters(in:.whitespaces)
        guard !rest.isEmpty, !rest.hasPrefix("前"), !rest.hasPrefix("之前"),
              let day = try resolve(String(s[r]),from:base) else { return nil }
        return (day,rest)
    }

    private static func weekday(_ text: String, from base: String) -> String? {
        let words = text.split(separator:" ").map(String.init)
        guard let last = words.last else { return nil }
        let index: Int, offset: Int?
        if let i = weekdays[last], words.count == 1 || (words.count == 2 && ["this","next"].contains(words[0])) {
            index = i
            // Keep the existing "next Friday" rule: strictly after today.
            offset = nil
        } else if let end = text.last, let i = cnWeek[String(end)] {
            var prefix = String(text.dropLast())
            if prefix.hasPrefix("下") { offset = 7; prefix.removeFirst() }
            else if prefix.hasPrefix("本") || prefix.hasPrefix("这") { offset = 0; prefix.removeFirst() }
            else { offset = nil }
            guard ["周","星期","礼拜"].contains(prefix) else { return nil }
            index = i
        } else { return nil }
        guard let date = Day.date(base) else { return nil }
        let current = (Day.calendar.component(.weekday,from:date)+5)%7
        if let offset { return Day.offset(base,index-current+offset) }
        let gap = (index-current+7)%7
        return Day.offset(base,gap == 0 && words.first == "next" ? 7 : gap)
    }

    private static func dayNumber(_ word: String) throws -> Int? {
        let digits = word.prefix { $0.isNumber }
        guard (1...2).contains(digits.count), let n = Int(digits) else { return nil }
        let suffix = word.dropFirst(digits.count)
        if !suffix.isEmpty {
            let ordinal = (11...13).contains(n) ? "th" : [1:"st",2:"nd",3:"rd"][n%10] ?? "th"
            guard suffix == ordinal else { throw Deadline.InputError.format }
        }
        return n
    }

    /// nil means ordinary text. A recognizable but invalid date must never
    /// become a different appointment, especially when a clock follows it.
    static func resolve(_ text: String, from base: String, withClock: Bool = false) throws -> String? {
        if let shift = shifts[text] { return Day.offset(base,shift) }
        if let day = weekday(text,from:base) { return day }
        let parts = text.split(separator:" ").map(String.init)
        if parts.count == 3, parts[0] == "in", ["day","days","week","weeks"].contains(parts[2]) {
            guard let n = Int(parts[1]) ?? ["a":1,"one":1,"two":2,"three":3][parts[1]],
                  (0...999).contains(n) else { throw Deadline.InputError.format }
            return Day.offset(base,n*(parts[2].hasPrefix("week") ? 7 : 1))
        }
        if text.hasSuffix("天后") || text.hasSuffix("周后") {
            let n = String(text.dropLast(2))
            if let count = Int(n) ?? numbers[n], (0...99).contains(count) {
                return Day.offset(base,count*(text.hasSuffix("周后") ? 7 : 1))
            }
        }
        if text.count == 10 && text.range(of:#"^[0-9]{4}-[0-9]{2}-[0-9]{2}$"#,options:.regularExpression) != nil {
            guard Day.date(text) != nil else { throw Deadline.InputError.format }
            return text
        }
        let month: Int, number: Int, explicit: Int?
        if (2...3).contains(parts.count), months[parts[0]] != nil || months[parts[1]] != nil {
            let monthFirst = months[parts[0]] != nil
            guard let m = months[parts[monthFirst ? 0 : 1]],
                  let n = try dayNumber(parts[monthFirst ? 1 : 0]) else { return nil }
            if parts.count == 3 {
                guard parts[2].count == 4, let y = Int(parts[2]) else { return nil }
                explicit = y
            } else { explicit = nil }
            month = m
            number = n
        } else if (text.contains("月") && text.range(of:#"^([0-9]{4}年)?[0-9]{1,2}月[0-9]{1,2}[日号]?$"#,options:.regularExpression) != nil) ||
                    (withClock && text.contains("/") && text.range(of:#"^[0-9]{1,2}/[0-9]{1,2}$"#,options:.regularExpression) != nil) {
            let values = text.split(whereSeparator:{ !$0.isNumber }).compactMap { Int($0) }
            explicit = values.count == 3 ? values[0] : nil
            month = values[values.count-2]
            number = values[values.count-1]
        } else { return nil }
        guard let year = Int(base.prefix(4)) else { throw Deadline.InputError.format }
        for y in (explicit ?? year)...(explicit ?? (year+8)) where (1...9999).contains(y) {
            let key = String(format:"%04d-%02d-%02d",y,month,number)
            if (explicit != nil || key >= base), Day.date(key) != nil { return key }
        }
        throw Deadline.InputError.format
    }

    // Restrict M/D to timed appointments so ordinary titles like "Read 1/2"
    // keep their meaning. Reuse the usual validation and next-occurrence rule.
    static func takeDay(_ words: inout [String], from base: String, allowEmpty: Bool,
                        withClock: Bool = false) throws -> String? {
        guard let last = words.last, allowEmpty || words.count > 1 else { return nil }
        if ["later","以后"].contains(clean(last)) { words.removeLast(); return Day.later }
        for length in (1...min(4,words.count)).reversed() {
            let tokens = words.suffix(length).map(clean)
            guard looksLikeDay(tokens[0]) else { continue }
            // An unqualified title like "Black Friday" is easy to mistake for
            // a schedule. Require "on", a modifier or a clock for a bare weekday.
            if length == 1, weekdays[tokens[0]] != nil, !allowEmpty,
               words.dropLast().last?.lowercased() != "on" { continue }
            guard let day = try resolve(tokens.joined(separator:" "),from:base,withClock:withClock) else { continue }
            var count = length
            if words.count > length && words[words.count-length-1].lowercased() == "on" { count += 1 }
            guard allowEmpty || words.count > count else { return nil }
            words.removeLast(count)
            return day
        }
        return nil
    }
}
