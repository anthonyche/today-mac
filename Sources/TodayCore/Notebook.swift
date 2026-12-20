import Foundation
import Darwin

public enum NotebookError: LocalizedError {
    case format(String,Int), conflict, invalid, busy
    public var errorDescription: String? {
        switch self {
        case .format(let day,let line): return "Check \(day).md, line \(line). Check the checkbox, note or Today metadata. Your file was left untouched."
        case .conflict: return "Files changed outside Today. Reload before making another change."
        case .invalid: return "Invalid day, time or task. No changes saved."
        case .busy: return "Notebook busy. Please try again."
        }
    }
}

public enum Markdown {
    public static func encode(_ entries: [Entry], day: String) -> String {
        "# \(day)\n\n" + entries.map(\.markdown).joined(separator: "\n") + "\n"
    }

    public static func decode(_ text: String, day: String) throws -> [Entry] {
        var items: [Entry] = []
        var heading = false
        var hasMetadata = false
        var afterStep = false
        var hasNow = false
        for (index,line) in text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n").enumerated() {
            let error = NotebookError.format(day, index+1)
            if line.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            if line == "# " + day && items.isEmpty && !heading { heading = true; continue }
            let stepPrefix = "    <!-- today: due="
            if line.hasPrefix(stepPrefix), line.hasSuffix(" -->") {
                guard afterStep, let count = items.last?.subtasks.count, count > 0,
                      let due = Deadline(token:String(line.dropFirst(stepPrefix.count).dropLast(4))) else { throw error }
                let i = items.count - 1
                items[i].subtasks[count-1].deadline = due
                afterStep = false
                continue
            }
            afterStep = false
            let prefix = "  <!-- today: "
            if line.hasPrefix(prefix), line.hasSuffix(" -->") {
                guard !items.isEmpty, !hasMetadata else { throw error }
                hasMetadata = true
                let i = items.count - 1
                let fields = line.dropFirst(prefix.count).dropLast(4).split(separator:" ")
                guard !fields.isEmpty else { throw error }
                var keys = Set<Substring>()
                for field in fields {
                    let key = field.prefix { $0 != "=" }
                    guard keys.insert(key).inserted else { throw error }
                    if field.hasPrefix("due="), let due = Deadline(token:String(field.dropFirst(4))) {
                        items[i].deadline = due
                    } else if field == "now" {
                        if items[i].open && day != Day.later {
                            guard !hasNow else { throw error }
                            items[i].isNow = true
                            hasNow = true
                        }
                    } else if field.hasPrefix("q="), let q = Quadrant(rawValue:String(field.dropFirst(2))) {
                        items[i].quadrant = q
                    } else if field.hasPrefix("done="), let n = Int(field.dropFirst(5)), n > 0, n < Int.max {
                        if items[i].done { items[i].completionOrder = n }
                    } else { throw error }
                }
                continue
            }
            if line.hasPrefix("  > ") && !items.isEmpty {
                let j = items.count - 1
                let value = String(line.dropFirst(4))
                let sep = items[j].note.isEmpty ? "" : "\n"
                items[j].note += sep + value
                continue
            }
            if line.hasPrefix("  - [") {
                let mark = String(line.prefix(8)).lowercased()
                let title = String(line.dropFirst(8))
                guard !items.isEmpty, ["  - [ ] ", "  - [x] "].contains(mark),
                      !title.trimmingCharacters(in:.whitespaces).isEmpty else { throw error }
                afterStep = true
                items[items.count-1].subtasks.append(Subtask(title, done:mark == "  - [x] "))
                continue
            }
            let mark = String(line.prefix(6))
            guard ["- [ ] ", "- [x] ", "- [X] ", "- [-] "].contains(mark) else { throw error }
            var title = String(line.dropFirst(6))
            var clock: String?
            if title.hasPrefix("@@") { title.removeFirst() }
            else if title.first == "@", let space = title.firstIndex(of: " "),
                    let t = Day.time(String(title[..<space].dropFirst())) {
                clock = t
                title = String(title[space...].dropFirst())
            }
            guard !title.trimmingCharacters(in: .whitespaces).isEmpty else { throw error }
            hasMetadata = false
            items.append(Entry(title,time:clock,done:mark.lowercased() == "- [x] ", parked:mark == "- [-] "))
        }
        return items
    }
}

// A move can change two files. Stage the complete patch before replacing either.
// Reopening can safely finish a partially applied patch without duplicating tasks.
public final class Notebook {
    public let root: URL
    private let fm = FileManager.default
    private var snapshot: [String:Data] = [:]
    private var previous: Plan?
    private var journal: URL { root.appendingPathComponent(".pending.json") }

    public init(_ root: URL) { self.root = root }

    private struct Patch: Codable {
        let day: String
        let old: Data?
        let new: Data
    }

    private func valid(_ day: String) -> Bool { day == Day.later || Day.date(day) != nil }

    private func locked<T>(_ action: () throws -> T) throws -> T {
        try fm.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let fd = open(root.appendingPathComponent(".lock").path, O_RDWR | O_CREAT | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { throw NotebookError.busy }
        defer { close(fd) }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else { throw NotebookError.busy }
        defer { flock(fd, LOCK_UN) }
        if fm.fileExists(atPath: journal.path) {
            try apply(JSONDecoder().decode([Patch].self, from: Data(contentsOf: journal)))
        }
        return try action()
    }

    private func file(_ day: String) -> URL { root.appendingPathComponent(day + ".md") }

    private func read(_ day: String) throws -> Data? {
        let url = file(day)
        guard fm.fileExists(atPath:url.path) else { return nil }
        guard try url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true else { throw NotebookError.conflict }
        return try Data(contentsOf:url)
    }

    private func apply(_ patches: [Patch]) throws {
        for p in patches {
            guard valid(p.day) else { throw NotebookError.invalid }
            let existing = try read(p.day)
            if existing == p.new { continue }
            guard existing == p.old else { throw NotebookError.conflict }
            try p.new.write(to:file(p.day), options:.atomic)
        }
        try fm.removeItem(at:journal)
    }

    public func load() throws -> Plan {
        try locked {
            var pages: [String:[Entry]] = [:]
            var bytes: [String:Data] = [:]
            for name in try fm.contentsOfDirectory(atPath:root.path) where name.hasSuffix(".md") {
                let key = String(name.dropLast(3))
                guard valid(key), let data = try read(key) else { continue }
                guard let text = String(data:data,encoding:.utf8) else { throw NotebookError.format(key,1) }
                if data == snapshot[key], let page = previous?.pages[key] {
                    pages[key] = page
                } else { pages[key] = try Markdown.decode(text,day:key) }
                bytes[key] = data
            }
            snapshot = bytes
            let plan = Plan(pages)
            previous = plan
            return plan
        }
    }

    public func save(_ plan: Plan) throws {
        try locked {
            guard let previous else { throw NotebookError.conflict }
            let keys = Set(previous.pages.keys).union(plan.pages.keys)
            var changes: [Patch] = []
            for key in keys.sorted() where plan.pages[key] != previous.pages[key] {
                guard valid(key) else { throw NotebookError.invalid }
                let rows = plan.pages[key,default:[]]
                guard rows.allSatisfy({
                    !$0.title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty &&
                    !$0.title.contains(where:\.isNewline) && !$0.note.contains("\r") &&
                    $0.subtasks.allSatisfy { step in
                        !step.title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty &&
                        !step.title.contains(where:\.isNewline)
                    } &&
                    ($0.time == nil || Day.time($0.time!) == $0.time) && !($0.done && $0.parked)
                }) else { throw NotebookError.invalid }
                let bytes = Data(Markdown.encode(rows, day:key).utf8)
                guard try read(key) == snapshot[key] else { throw NotebookError.conflict }
                changes.append(Patch(day:key,old:snapshot[key],new:bytes))
            }
            if !changes.isEmpty {
                try JSONEncoder().encode(changes).write(to:journal, options:.atomic)
                try apply(changes)
                for p in changes { snapshot[p.day] = p.new }
            }
            self.previous = plan
        }
    }
}
