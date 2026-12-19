import Foundation

public enum Day {
    public static let later = "Later"

    // Use local civil days, independent of the user's choice of calendar.
    public static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .autoupdatingCurrent
        return c
    }

    public static func key(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    public static func date(_ key: String) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, key.count == 10,
              let d = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)),
              self.key(d) == key else { return nil }
        return d
    }

    public static func offset(_ day: String, _ delta: Int) -> String {
        guard let date = date(day), let shifted = calendar.date(byAdding: .day, value: delta, to: date) else { return day }
        return key(shifted)
    }

    public static func label(_ day: String, year: Bool = false) -> String {
        guard let d = date(day) else { return day }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = calendar
        f.dateFormat = year ? "EEE, MMM d, yyyy" : "EEEE, MMMM d"
        return f.string(from: d)
    }

    public static func time(_ value: String) -> String? {
        let parts = value.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, [1,2].contains(parts[0].count), parts[1].count == 2,
              value.allSatisfy({ $0.isNumber || $0 == ":" }),
              let h = Int(parts[0]), let m = Int(parts[1]), (0...23).contains(h), (0...59).contains(m) else { return nil }
        return String(format: "%02d:%02d", h, m)
    }
}

public struct Subtask: Equatable, Identifiable {
    public let id = UUID()
    public var title: String
    public var done: Bool

    public init(_ title: String, done: Bool = false) {
        self.title = title
        self.done = done
    }

    public var markdown: String { "  - [\(done ? "x" : " ")] " + title }
}

public struct Entry: Equatable, Identifiable {
    public var id = UUID()
    public var title: String
    public var time: String?
    public var note: String
    public var done: Bool
    public var parked: Bool
    public var subtasks: [Subtask]
    public var completedSteps: Int { subtasks.filter(\.done).count }
    public var open: Bool { !done && !parked }

    public init(_ title: String, time: String? = nil, note: String = "", done: Bool = false, parked: Bool = false,
                subtasks: [Subtask] = []) {
        self.title = title
        self.time = time
        self.note = note
        self.done = done
        self.parked = parked
        self.subtasks = subtasks
    }

    public var markdown: String {
        let mark = done ? "x" : parked ? "-" : " "
        let prefix = time.map { "@\($0) " } ?? ""
        let text = title.hasPrefix("@") && prefix.isEmpty ? "@" + title : title
        let body = note.isEmpty ? "" : "\n" + note.components(separatedBy: "\n").map { "  > " + $0 }.joined(separator: "\n")
        return (["- [\(mark)] " + prefix + text + body] + subtasks.map(\.markdown)).joined(separator:"\n")
    }
}

public struct Plan: Equatable {
    public var pages: [String:[Entry]]
    public init(_ pages: [String:[Entry]] = [:]) { self.pages = pages }

    public func day(of id: UUID) -> String? {
        pages.keys.first { k in pages[k]?.contains { $0.id == id } == true }
    }

    public func entry(_ id: UUID) -> Entry? {
        guard let d = day(of: id) else { return nil }
        return pages[d]?.first { $0.id == id }
    }

    public mutating func change(_ id: UUID, _ update: (inout Entry) -> Void) {
        guard let d = day(of: id), let index = pages[d]?.firstIndex(where: { $0.id == id }) else { return }
        update(&pages[d]![index])
    }

    public mutating func move(_ id: UUID, to dest: String, at index: Int? = nil) {
        guard let d = day(of: id), let i = pages[d]?.firstIndex(where: { $0.id == id }) else { return }
        var e = pages[d]!.remove(at: i)
        e.parked = false
        let count = pages[dest]?.count ?? 0
        pages[dest, default: []].insert(e, at: max(0, min(index ?? count, count)))
    }

    public mutating func reorder(_ id: UUID, by delta: Int) {
        guard let d = day(of: id), let i = pages[d]?.firstIndex(where: { $0.id == id }) else { return }
        move(id, to: d, at: i + delta)
    }

    public func unfinished(before today: String) -> [Entry] {
        pages.keys.filter { $0 != Day.later && $0 < today }.sorted().flatMap { pages[$0, default: []].filter(\.open) }
    }

    public mutating func carry(before today: String, to target: String?) {
        for key in pages.keys.sorted() where key != Day.later && key < today {
            let items = pages[key, default: []].filter(\.open)
            if let target {
                pages[key]?.removeAll(where: \.open)
                pages[target, default: []].append(contentsOf: items)
            } else {
                for i in pages[key, default: []].indices where pages[key]![i].open {
                    pages[key]![i].parked = true
                }
            }
        }
    }

    public func search(_ query: String) -> [(String,Entry)] {
        pages.keys.sorted(by: >).flatMap { day in
            pages[day, default: []].filter {
                query.isEmpty || ($0.title + " " + $0.note + " " + day).localizedCaseInsensitiveContains(query) ||
                $0.subtasks.contains { $0.title.localizedCaseInsensitiveContains(query) }
            }.map { (day, $0) }
        }
    }

    public func report(ending today: String) -> String {
        let first = Day.offset(today, -6)
        var out = "# \(first) – \(today)\n"
        for n in 0...6 {
            let d = Day.offset(first, n)
            let done = pages[d, default: []].filter(\.done)
            if !done.isEmpty {
                out += "\n## \(d)\n" + done.map { entry in
                    // A weekly update can be shared. Keep invitation tokens in the notebook.
                    var summary = entry
                    let meeting = entry.meeting
                    summary.title = meeting.title
                    summary.note = meeting.note
                    for i in summary.subtasks.indices {
                        summary.subtasks[i].title = MeetingText(entry.subtasks[i].title).title
                    }
                    return summary.markdown
                }.joined(separator: "\n") + "\n"
            }
        }
        if !out.contains("## ") { out += "\nNo tasks completed in this period.\n" }
        return out
    }
}
