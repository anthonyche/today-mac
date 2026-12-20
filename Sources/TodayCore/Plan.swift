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
    public var deadline: Deadline?
    public var done: Bool

    public init(_ title: String, done: Bool = false) {
        self.title = title
        self.done = done
    }

    public var markdown: String {
        let text = "  - [\(done ? "x" : " ")] " + title
        return text + (deadline.map { "\n    <!-- today: due=\($0.token) -->" } ?? "")
    }
}

public enum Quadrant: String, CaseIterable {
    case both = "important-urgent", important, urgent, neither

    public var label: String {
        switch self {
        case .both: return "Important · Urgent"
        case .important: return "Important · Not urgent"
        case .urgent: return "Not important · Urgent"
        case .neither: return "Not important · Not urgent"
        }
    }
}

public struct Entry: Equatable, Identifiable {
    public var id = UUID()
    public var title: String
    public var time: String?
    public var note: String
    public var deadline: Deadline?
    public var done: Bool
    public var parked: Bool
    public var subtasks: [Subtask]
    public var quadrant: Quadrant?
    public var isNow = false
    public var completionOrder: Int?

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

        var lines = ["- [\(mark)] " + prefix + text]
        if !planningFields.isEmpty { lines.append("  <!-- today: \(planningFields.joined(separator:" ")) -->") }
        if !note.isEmpty { lines += note.components(separatedBy:"\n").map { "  > " + $0 } }
        return (lines + subtasks.map(\.markdown)).joined(separator:"\n")
    }

    // Keep ordinary checklists unchanged. Metadata is separate from editable text.
    var planningFields: [String] {
        var fields: [String] = []
        if let deadline { fields.append("due=" + deadline.token) }
        if let quadrant { fields.append("q=" + quadrant.rawValue) }
        if isNow && open { fields.append("now") }
        if done, let completionOrder { fields.append("done=\(completionOrder)") }
        return fields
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

    // Now is exclusive. Switching focus is one undoable change.
    public mutating func toggleNow(_ id: UUID, today: String) {
        guard day(of:id) == today, let item = entry(id), item.open else { return }
        for key in Array(pages.keys) {
            for index in pages[key]!.indices where pages[key]![index].isNow {
                pages[key]![index].isNow = false
            }
        }
        if !item.isNow { change(id) { $0.isNow = true } }
    }

    public mutating func toggleDone(_ id: UUID) {
        guard let day = day(of:id) else { return }
        var last = pages[day]?.compactMap(\.completionOrder).max() ?? 0
        // A hand-edited Markdown file can use the largest supported number.
        if last >= Int.max - 1, let rows = pages[day] {
            let ordered = rows.indices.filter { rows[$0].done }.sorted {
                (rows[$0].completionOrder ?? 0) < (rows[$1].completionOrder ?? 0)
            }
            for (rank,index) in ordered.enumerated() { pages[day]![index].completionOrder = rank + 1 }
            last = ordered.count
        }
        change(id) {
            $0.done.toggle()
            $0.parked = false
            $0.isNow = false
            $0.completionOrder = $0.done ? last + 1 : nil
        }
    }

    public mutating func move(_ id: UUID, to dest: String, at index: Int? = nil) {
        guard let d = day(of: id), let i = pages[d]?.firstIndex(where: { $0.id == id }) else { return }
        var e = pages[d]!.remove(at: i)
        e.parked = false
        if d != dest { e.isNow = false }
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
            var items = pages[key, default: []].filter(\.open)
            for i in items.indices { items[i].isNow = false }
            if let target {
                pages[key]?.removeAll(where: \.open)
                pages[target, default: []].append(contentsOf: items)
            } else {
                for i in pages[key, default: []].indices where pages[key]![i].open {
                    pages[key]![i].parked = true
                    pages[key]![i].isNow = false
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
                    summary.deadline = nil
                    summary.quadrant = nil
                    summary.completionOrder = nil
                    let meeting = entry.meeting
                    summary.title = meeting.title
                    summary.note = meeting.note
                    for i in summary.subtasks.indices {
                        summary.subtasks[i].deadline = nil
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
