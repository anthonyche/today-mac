import AppKit
import ServiceManagement
import SwiftUI
import TodayCore

enum Shortcut: String, CaseIterable {
    case optionSpace = "⌥ Space", controlOptionSpace = "⌃ ⌥ Space", commandShiftSpace = "⇧ ⌘ Space", controlOptionT = "⌃ ⌥ T"
}

enum Field: Hashable { case add, title, note, time, find }
enum Mode { case list, find, editor, settings, report }

protocol LoginItem {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
}

extension SMAppService: LoginItem {}

final class Model: ObservableObject {
    @Published var plan = Plan()
    @Published var today: String
    @Published var page: String
    @Published var mode = Mode.list
    @Published var showLater = false
    @Published var selected: UUID?
    @Published var input = ""
    @Published var query = ""
    @Published var draft = Entry("")
    @Published var editTime = ""
    @Published var focus: Field? = nil
    @Published var notice = ""
    @Published var problem = ""
    @Published var hotkeyError = false
    @Published var shortcut: Shortcut
    @Published var autoCarry: Bool
    @Published private(set) var showInDock: Bool
    @Published private(set) var loginStatus: SMAppService.Status = .notRegistered
    @Published private(set) var loginIssue = ""
    @Published var history: [Plan] = []
    @Published var scrollTarget: UUID?
    var register: ((Shortcut) -> Bool)?
    var applyDock: ((Bool) -> Bool)?
    var hide: (() -> Void)?
    private let book: Notebook?
    private let defaults: UserDefaults
    private let loginItem: LoginItem?
    private var fade: DispatchWorkItem?

    init(book: Notebook?, now: String = Day.key(Date()), defaults: UserDefaults = .standard,
         loginItem: LoginItem? = nil) {
        self.book = book
        self.defaults = defaults
        self.loginItem = loginItem
        today = now
        page = now
        shortcut = Shortcut(rawValue: defaults.string(forKey:"globalKey") ?? "") ?? .optionSpace
        autoCarry = defaults.bool(forKey:"autoCarry")
        showInDock = defaults.bool(forKey:"showInDock")
    }

    var todayEntries: [Entry] { plan.pages[page, default:[]] }
    var later: [Entry] { plan.pages[Day.later, default:[]] }
    var visible: [Entry] { todayEntries + (showLater ? later : []) }
    var pending: [Entry] { plan.unfinished(before:today) }

    func flash(_ text: String) {
        notice = text
        fade?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.notice = "" }
        fade = work
        DispatchQueue.main.asyncAfter(deadline:.now()+2.5, execute:work)
    }

    func todayChanged(_ key: String) {
        guard key != today else { return }
        if page == today { page = key; selected = nil }
        today = key
    }

    func refresh() {
        guard let book else { return }
        todayChanged(Day.key(Date()))
        do {
            let read = try book.load()
            if read != plan {
                history = []
                plan = read
                if let selected, read.day(of:selected) == nil { self.selected = nil }
            }
            problem = ""
            if autoCarry && !pending.isEmpty && mode != .editor { carry(today) }
        } catch { problem = error.localizedDescription }
    }

    @discardableResult
    func commit(_ update: (inout Plan) -> Void) -> Bool {
        guard problem.isEmpty else { return false }
        var next = plan
        update(&next)
        if next == plan { return true }
        do {
            try book?.save(next)
            if history.count >= 40 { history.removeFirst() }
            history.append(plan)
            plan = next
            return true
        } catch { problem = error.localizedDescription; return false }
    }

    func undo() {
        guard let last = history.last, problem.isEmpty else { return }
        do {
            try book?.save(last)
            plan = last
            history.removeLast()
            selected = nil
            flash("Undone")
        } catch { problem = error.localizedDescription }
    }

    func openFolder() {
        if let path = book?.root { NSWorkspace.shared.open(path) }
    }

    func changeShortcut(_ key: Shortcut) {
        if register?(key) == true {
            shortcut = key
            hotkeyError = false
            defaults.set(key.rawValue, forKey:"globalKey")
        } else { flash("Shortcut in use. Try another.") }
    }

    func setAuto(_ yes: Bool) {
        autoCarry = yes
        defaults.set(yes, forKey:"autoCarry")
        if yes && !pending.isEmpty { carry(today) }
    }

    func setDock(_ visible: Bool) {
        guard applyDock?(visible) == true else {
            flash("Couldn’t change the Dock icon. Try again.")
            return
        }
        showInDock = visible
        defaults.set(visible, forKey:"showInDock")
    }

    // macOS owns this setting. It can change outside Today at any time.
    func refreshLogin() {
        guard let loginItem else { return }
        loginStatus = loginItem.status
        loginIssue = ""
    }

    func setLogin(_ enabled: Bool) {
        guard let loginItem else {
            loginIssue = "Open the installed Today.app to change this setting."
            return
        }
        refreshLogin()
        if enabled && loginStatus == .requiresApproval {
            openLoginSettings()
            return
        }
        guard enabled != (loginStatus == .enabled) else { return }
        do {
            if enabled { try loginItem.register() }
            else { try loginItem.unregister() }
            refreshLogin()
        } catch {
            refreshLogin()
            if enabled != (loginStatus == .enabled) && loginStatus != .requiresApproval {
                loginIssue = "Couldn’t update the login item. " + error.localizedDescription
            }
        }
    }

    func openLoginSettings() { SMAppService.openSystemSettingsLoginItems() }

    func carry(_ target: String?) {
        if commit({ $0.carry(before:today,to:target) }) {
            if target == Day.later { showLater = true }
            flash(target == nil ? "Kept on original dates" : "Moved to \(target == today ? "today" : "Later")")
        }
    }

    func go(_ day: String) {
        mode = .list
        page = day
        selected = nil
        focus = nil
    }

    func add() {
        guard let value = Capture(input,on:page,today:today) else { return }
        if commit({ $0.pages[value.day,default:[]].append(value.entry) }) {
            input = ""
            if value.day == Day.later { showLater = true }
            if value.day != page && value.day != Day.later { flash("Added for " + Day.label(value.day)) }
            else { scrollTarget = value.entry.id }
            selected = nil
            focus = .add
        }
    }

    func toggle(_ id: UUID) {
        if commit({ $0.change(id) { $0.done.toggle(); $0.parked = false } }) {
            selected = id
            focus = nil
        }
    }

    func move(_ id: UUID, to day: String, at index: Int? = nil) {
        let origin = plan.day(of:id)
        if commit({ $0.move(id,to:day,at:index) }) {
            focus = nil
            if origin != day {
                selected = nil
                flash("Moved to " + (day == today ? "today" : day == Day.later ? "Later" : Day.label(day)))
            } else { selected = id }
        }
    }

    func drop(_ id: UUID, before target: UUID?, on day: String) -> Bool {
        guard plan.entry(id) != nil else { return false }
        let items = plan.pages[day,default:[]]
        let index = items.firstIndex { $0.id == target }
        move(id,to:day,at:index)
        return true
    }

    func remove(_ id: UUID) {
        guard let d = plan.day(of:id) else { return }
        if commit({ $0.pages[d]?.removeAll(where: { $0.id == id }) }) {
            selected = nil
            flash("Removed · ⌘Z to undo")
        }
    }

    func edit(_ item: Entry, field: Field = .title) {
        selected = item.id
        draft = item
        editTime = item.time ?? ""
        mode = .editor
        focus = field
    }

    func saveEdit() {
        var value = draft
        value.title = value.title.trimmingCharacters(in:.whitespacesAndNewlines)
        value.note = value.note.trimmingCharacters(in:.whitespacesAndNewlines)
        if value.title.isEmpty { flash("Enter a task title"); return }
        if editTime.isEmpty { value.time = nil }
        else if let clock = Day.time(editTime) { value.time = clock }
        else { flash("Use 24-hour time, like 14:30"); return }
        guard plan.entry(value.id) != nil else { flash("Task changed on disk. Reopen it."); return }
        if commit({ $0.change(value.id) { $0 = value } }) {
            draft = Entry("")
            mode = .list
            focus = nil
            scrollTarget = value.id
        }
    }

    func find() { query = ""; mode = .find; focus = .find }

    func reveal(_ item: Entry, on day: String) {
        go(day == Day.later ? today : day)
        if day == Day.later { showLater = true }
        selected = item.id
        DispatchQueue.main.async { self.scrollTarget = item.id }
    }

    func copyReport() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(plan.report(ending:page), forType:.string)
        flash("Copied Markdown")
    }

    func export() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Week-ending-\(page).md"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                if let root = book?.root, url.deletingLastPathComponent().standardizedFileURL.path == root.standardizedFileURL.path {
                    flash("Choose a folder outside your notebook")
                    return
                }
                try plan.report(ending:page).write(to:url,atomically:true,encoding:.utf8)
                flash("Saved Markdown")
            } catch { flash(error.localizedDescription) }
        }
    }

    func select(_ id: UUID) { focus = nil; selected = id }
    func step(_ delta: Int) {
        let list = visible
        guard !list.isEmpty else { return }
        let index = list.firstIndex { $0.id == selected } ?? (delta == 1 ? -1 : list.count)
        select(list[max(0,min(list.count - 1,index + delta))].id)
        scrollTarget = selected
    }

    // Leave typing, selection, IME composition and text-editing shortcuts to AppKit.
    func key(_ e: NSEvent) -> Bool {
        let f = e.modifierFlags.intersection([.command,.option,.control,.shift])
        let code = e.keyCode
        let key = e.charactersIgnoringModifiers?.lowercased()
        if (NSApp.keyWindow?.firstResponder as? NSTextView)?.hasMarkedText() == true { return false }
        if code == 53 {
            if mode == .list { hide?() }
            else { focus = nil; draft = Entry(""); mode = .list }
            return true
        }
        if mode == .editor {
            if f == .command && code == 36 { saveEdit(); return true }
            return false
        }
        if mode != .list { return false }
        if f == .command {
            if key == "f" { find(); return true }
            if key == "n" { selected = nil; focus = .add; return true }
            if key == "," { mode = .settings; focus = nil; return true }
            if key == "z" && (focus == nil || input.isEmpty) { undo(); return true }
        }
        if focus != nil && !(focus == .add && input.isEmpty && [125,126].contains(code)) { return false }
        if f.isEmpty {
            if [125,126].contains(code) { step(code == 125 ? 1 : -1); return true }
            if code == 36 { focus = .add; selected = nil; return true }
            if code == 49, let id = selected { toggle(id); return true }
            if code == 123 || code == 124 { go(Day.offset(page,code == 123 ? -1 : 1)); return true }
        }
        if f == .command, let id = selected, let entry = plan.entry(id) {
            switch code {
            case 125,126:
                commit { $0.reorder(id,by:code == 125 ? 1 : -1) }
                scrollTarget = id
            case 124: move(id,to:Day.offset(page,1))
            case 123: move(id,to:today)
            case 51: remove(id)
            default:
                if key == "r" { edit(entry, field:.note) }
                else if key == "e" { edit(entry) }
                else if key == "l" { move(id,to:Day.later) }
                else { return false }
            }
            return true
        }
        return false
    }
}
