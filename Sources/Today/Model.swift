import AppKit
import ServiceManagement
import SwiftUI
import TodayCore

enum Shortcut: String, CaseIterable {
    case optionSpace = "⌥ Space", controlOptionSpace = "⌃ ⌥ Space", commandShiftSpace = "⇧ ⌘ Space", controlOptionT = "⌃ ⌥ T"
}

enum Field: Hashable { case add, subtask(UUID), title, note, time, find }
enum Mode { case list, find, editor, deadline, settings, report }

struct DeadlineDraft {
    var parent: UUID?
    var step: UUID?
    var title = ""
    var original: Deadline?
    var date = Date()
    var clock = ""
    var aoe = false

    func value() throws -> Deadline {
        let text = clock.trimmingCharacters(in:.whitespaces)
        return try Deadline(day:Day.key(date),time:text.isEmpty ? nil : text,aoe:aoe)
    }
}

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
    @Published var matrix = false
    @Published var showDone = true
    @Published private(set) var settling = Set<UUID>()
    private var finishingNow: UUID?
    private var completions = [UUID:DispatchWorkItem]()
    @Published var selected: UUID?
    @Published var input = ""
    @Published var expanded = Set<UUID>()
    @Published var stepParent: UUID?
    @Published var editingStep: UUID?
    @Published var stepText = ""
    @Published var offer: CalendarOffer?
    @Published private(set) var calendarBusy = false
    @Published private(set) var calendarError = ""
    private var exported = [UUID:Date]()
    private let writer: CalendarWriter?
    var openMeeting: (URL) -> Bool = { NSWorkspace.shared.open($0) }

    func join(_ link: MeetingLink) {
        if !openMeeting(link.url) { flash("Couldn't open the meeting link.") }
    }

    var localZone: () -> TimeZone = { .current }
    var reference: () -> Date = { Date() }
    @Published var query = ""
    @Published var draft = Entry("")
    @Published var deadlineDraft = DeadlineDraft()
    @Published var editTime = ""
    @Published var focus: Field? = nil
    @Published var notice = ""
    @Published private(set) var canUndoRemoval = false
    @Published var problem = ""
    @Published var hotkeyError = false
    @Published var shortcut: Shortcut
    @Published var autoCarry: Bool
    @Published private(set) var showInDock: Bool
    @Published private(set) var keepOpen: Bool
    enum Resize { case smaller, larger, reset }
    var resize: ((Resize) -> Void)?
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
         loginItem: LoginItem? = nil, calendar: CalendarWriter? = nil) {
        self.writer = calendar
        self.book = book
        self.defaults = defaults
        self.loginItem = loginItem
        today = now
        page = now
        shortcut = Shortcut(rawValue: defaults.string(forKey:"globalKey") ?? "") ?? .optionSpace
        autoCarry = defaults.bool(forKey:"autoCarry")
        showInDock = defaults.bool(forKey:"showInDock")
        keepOpen = defaults.object(forKey:"keepOpen") as? Bool ?? true
    }

    var todayEntries: [Entry] { plan.pages[page, default:[]] }
    var later: [Entry] { plan.pages[Day.later, default:[]] }
    var activeEntries: [Entry] {
        var rows = todayEntries.filter { !$0.done || settling.contains($0.id) }
        if !matrix, page == today, let i = rows.firstIndex(where:\.isNow) ?? rows.firstIndex(where:{ $0.id == finishingNow }) {
            let current = rows.remove(at:i)
            rows.insert(current,at:0)
        }
        return rows
    }

    var doneEntries: [Entry] {
        todayEntries.filter { $0.done && !settling.contains($0.id) }
            .sorted { ($0.completionOrder ?? 0) > ($1.completionOrder ?? 0) }
    }

    var visible: [Entry] {
        let rows = activeEntries
        var result = matrix ? rows.filter { $0.quadrant == nil } : rows
        if matrix {
            for q in Quadrant.allCases { result += rows.filter { $0.quadrant == q } }
        }
        if showDone { result += doneEntries }
        if showLater { result += later }
        return result
    }

    func displayMatrix(_ enabled: Bool) {
        matrix = enabled
        if let id = stepParent ?? selected { scrollTarget = id }
    }

    func toggleDoneSection() {
        if showDone, let id = stepParent, plan.entry(id)?.done == true {
            if !stepText.isEmpty { flash("Save or cancel the subtask first."); return }
            cancelStep()
        }
        showDone.toggle()
        if !showDone, let id = selected, plan.entry(id)?.done == true { selected = nil }
    }

    func toggleNow(_ id: UUID) {
        guard plan.day(of:id) == today, plan.entry(id)?.open == true else { return }
        if commit({ $0.toggleNow(id,today:today) }) { scrollTarget = id }
    }

    func prioritize(_ id: UUID, _ quadrant: Quadrant?) {
        guard plan.entry(id)?.done == false else { return }
        if commit({ $0.change(id) { $0.quadrant = quadrant } }) { scrollTarget = id }
    }

    var pending: [Entry] { plan.unfinished(before:today) }

    func flash(_ text: String, undoRemoval: Bool = false) {
        canUndoRemoval = undoRemoval
        notice = text
        fade?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.notice = ""
            self?.canUndoRemoval = false
        }
        fade = work
        DispatchQueue.main.asyncAfter(deadline:.now() + (undoRemoval ? 5 : 2.5), execute:work)
    }

    func todayChanged(_ key: String) {
        guard key != today else { return }
        if page == today { page = key; selected = nil; finishAll() }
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
                reconcile()
                if let selected, read.day(of:selected) == nil { self.selected = nil }
            }
            problem = ""
            if autoCarry && !pending.isEmpty && mode != .editor && mode != .deadline { carry(today) }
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
            reconcile()
            return true
        } catch { problem = error.localizedDescription; return false }
    }

    func undo() {
        guard let last = history.last, problem.isEmpty else { return }
        do {
            try book?.save(last)
            // Show restored steps even if deleting the last one folded its parent.
            for item in (last.pages[page] ?? []) + (last.pages[Day.later] ?? []) where !item.subtasks.isEmpty {
                if let current = plan.entry(item.id), current.subtasks.count < item.subtasks.count {
                    expanded.insert(item.id)
                }
            }
            plan = last
            reconcile()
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

    func setKeepOpen(_ value: Bool) {
        keepOpen = value
        defaults.set(value,forKey:"keepOpen")
    }

    var panelSize: CGSize {
        guard let size = defaults.array(forKey:"panelSize") as? [Double], size.count == 2,
              size.allSatisfy({ $0.isFinite && $0 > 0 }) else { return PanelLayout.standard }
        return CGSize(width:size[0],height:size[1])
    }

    func rememberSize(_ size: CGSize) {
        if size == PanelLayout.standard { defaults.removeObject(forKey:"panelSize") }
        else { defaults.set([Double(size.width), Double(size.height)],forKey:"panelSize") }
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

    private func reconcile() {
        for id in settling where plan.day(of:id) != page || plan.entry(id)?.done != true {
            finishCompletion(id)
        }
        if let selected, plan.entry(selected) == nil { self.selected = nil }
        // A visible Undo must always refer to the latest removal.
        if canUndoRemoval { notice = ""; canUndoRemoval = false }
        if let offer, !offer.matches(plan) { self.offer = nil }
        if let id = stepParent, plan.entry(id) == nil { cancelStep() }
        expanded = expanded.filter { plan.entry($0) != nil }
    }

    func showSteps(_ id: UUID) {
        if expanded.contains(id) {
            if stepParent == id { cancelStep() }
            expanded.remove(id)
        } else { expanded.insert(id) }
    }

    func beginStep(_ id: UUID, editing: Subtask? = nil) {
        guard plan.entry(id) != nil else { return }
        if let stepParent, !stepText.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {
            if stepParent != id || editingStep != editing?.id { flash("Save or cancel the current subtask first.") }
            focus = .subtask(stepParent)
            scrollTarget = stepParent
            return
        }
        expanded.insert(id)
        selected = id
        stepParent = id
        editingStep = editing?.id
        stepText = editing?.title ?? ""
        focus = .subtask(id)
        scrollTarget = id
    }

    func cancelStep() {
        if let id = stepParent, plan.entry(id)?.subtasks.isEmpty == true { expanded.remove(id) }
        if let id = stepParent, focus == .subtask(id) { focus = nil }
        stepParent = nil
        stepText = ""
        editingStep = nil
    }

    // Parse old plain Markdown steps on demand too. Reading one never rewrites
    // a notebook or requests Calendar permission.
    func stepCapture(_ text: String, on day: String, entering: Bool = true) -> Capture? {
        guard text.contains(where:\.isNumber) || (entering && (text.localizedCaseInsensitiveContains("due") ||
              text.contains("截止") || text.contains("截至"))) else { return nil }
        return Capture(text,on:day,today:today,localZone:localZone(),reference:reference(),parseDeadline:entering)
    }

    func saveStep() {
        guard !calendarBusy, let id = stepParent, let item = plan.entry(id), let day = plan.day(of:id) else { return }
        let text = stepText.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !text.isEmpty else { cancelStep(); return }
        guard !text.contains(where:\.isNewline) else { flash("Enter one subtask at a time"); return }
        let value = stepCapture(text,on:day)
        if let issue = value?.issue { flash(issue); return }
        let title = value?.datedText ?? value?.withoutDeadline ?? text
        var step = Subtask(title)
        step.deadline = value?.entry.deadline
        let editing = editingStep != nil
        if let editingStep {
            guard let i = item.subtasks.firstIndex(where:{ $0.id == editingStep }) else { return }
            step = item.subtasks[i]
            step.title = title
            if let due = value?.entry.deadline { step.deadline = due }
            guard commit({ $0.change(id) { $0.subtasks[i] = step } }) else { return }
        } else {
            guard commit({ $0.change(id) { $0.subtasks.append(step) } }) else { return }
        }
        skipCalendar()
        if let value, value.moment != nil {
            cancelStep()
            offerStepCalendar(step,under:id,parsed:value)
        } else if editing {
            cancelStep()
        } else {
            stepText = ""
            focus = .subtask(id)
            scrollTarget = id
        }
    }

    func offerStepCalendar(_ step: Subtask, under parent: UUID, parsed: Capture? = nil) {
        guard !calendarBusy, let day = plan.day(of:parent),
              let value = parsed ?? stepCapture(step.title,on:day,entering:false),
              value.issue == nil, let when = value.moment else { return }
        let source = CalendarOffer.StepSource(parent:parent,day:day,text:step.title)
        let meeting = value.entry.meeting
        presentCalendar(CalendarOffer(id:step.id,title:meeting.title,moment:when,step:source,links:meeting.links))
    }

    func changeStep(_ parent: UUID, _ id: UUID, remove: Bool = false) {
        guard let index = plan.entry(parent)?.subtasks.firstIndex(where:{ $0.id == id }) else { return }
        if commit({ plan in
            plan.change(parent) {
                if remove { $0.subtasks.remove(at:index) }
                else { $0.subtasks[index].done.toggle() }
            }
        }), remove {
            if editingStep == id { cancelStep() }
            if plan.entry(parent)?.subtasks.isEmpty == true && stepParent != parent { expanded.remove(parent) }
            flash("Subtask deleted",undoRemoval:true)
        }
    }

    var capture: Capture? {
        Capture(input,on:page,today:today,localZone:localZone(),reference:reference())
    }

    func offerCalendar(_ item: Entry, at moment: Moment? = nil) {
        guard !calendarBusy, let day = plan.day(of:item.id), day != Day.later, let time = item.time else { return }
        do {
            let when = try moment ?? Moment.resolve(day:day,time:time,in:localZone())
            let meeting = item.meeting
            presentCalendar(CalendarOffer(id:item.id,title:meeting.title,moment:when,links:meeting.links))
        } catch { flash(error.localizedDescription) }
    }

    private func presentCalendar(_ event: CalendarOffer) {
        guard event.matches(plan) else { return }
        if exported[event.id] == event.moment.start {
            flash("Already added to Calendar")
            return
        }
        calendarError = ""
        offer = event
    }

    func skipCalendar() {
        if !calendarBusy { offer = nil; calendarError = "" }
    }

    func confirmCalendar() {
        guard let event = offer, !calendarBusy, let writer, event.matches(plan) else { return }
        calendarBusy = true
        calendarError = ""
        writer.authorize { [weak self] result in
            guard let self, self.calendarBusy else { return }
            defer { self.calendarBusy = false }
            guard self.offer == event, event.matches(self.plan) else { return }
            do {
                try result.get()
                try writer.save(event)
                self.exported[event.id] = event.moment.start
                self.offer = nil
                self.flash("Added to Calendar")
            } catch { self.calendarError = error.localizedDescription }
        }
    }

    func go(_ day: String) {
        skipCalendar()
        finishAll()
        cancelStep()
        mode = .list
        page = day
        selected = nil
        focus = nil
    }

    func add() {
        guard let value = capture, !calendarBusy else { return }
        if let issue = value.issue { flash(issue); return }
        if commit({ $0.pages[value.day,default:[]].append(value.entry) }) {
            input = ""
            skipCalendar()
            if let moment = value.moment { offerCalendar(value.entry,at:moment) }
            if value.day == Day.later { showLater = true }
            if value.day != page && value.day != Day.later { flash("Added for " + Day.label(value.day)) }
            else { scrollTarget = value.entry.id }
            selected = nil
            focus = .add
        }
    }

    // Save on click. Only the visual regrouping waits for the checkmark.
    func toggle(_ id: UUID, reduceMotion: Bool = false) {
        guard let item = plan.entry(id), let day = plan.day(of:id) else { return }
        let animate = !item.done && day == page && !reduceMotion
        if animate {
            if item.isNow { finishingNow = id }
            settling.insert(id)
        }
        guard commit({ $0.toggleDone(id) }) else { finishCompletion(id); return }
        selected = id
        focus = nil
        if day == Day.later { return }
        if item.done { scrollTarget = id; return }
        if stepParent == id { showDone = true }
        if animate {
            let work = DispatchWorkItem { [weak self] in
                withAnimation(.easeInOut(duration:0.23)) { self?.finishCompletion(id) }
            }
            completions[id] = work
            DispatchQueue.main.asyncAfter(deadline:.now()+0.50,execute:work)
        } else if !showDone { selected = nil }
    }

    func finishCompletion(_ id: UUID) {
        completions.removeValue(forKey:id)?.cancel()
        if finishingNow == id { finishingNow = nil }
        settling.remove(id)
        if selected == id && !showDone && plan.entry(id)?.done == true { selected = nil }
    }

    private func finishAll() {
        for id in settling { finishCompletion(id) }
    }

    @discardableResult
    func move(_ id: UUID, to day: String, at index: Int? = nil) -> Bool {
        let origin = plan.day(of:id)
        if commit({ $0.move(id,to:day,at:index) }) {
            focus = nil
            if origin != day {
                selected = nil
                flash("Moved to " + (day == today ? "today" : day == Day.later ? "Later" : Day.label(day)))
            } else { selected = id }
            return true
        }
        return false
    }

    func drop(_ id: UUID, before target: UUID?, on day: String, quadrant: Quadrant? = nil) -> Bool {
        guard let origin = plan.day(of:id), target != id, day == Day.later || day == page,
              target == nil || target.flatMap({ plan.day(of:$0) }) == day else { return false }
        if matrix && day == page {
            guard plan.entry(id)?.done == false else { return false }
            if let target, plan.entry(target)?.quadrant != quadrant { return false }
        }
        let remaining = plan.pages[day,default:[]].filter { $0.id != id }
        let index = remaining.firstIndex { $0.id == target }
        // A transfer from Later and its priority change share one save and Undo.
        guard commit({ next in
            next.move(id,to:day,at:index)
            if matrix && day == page { next.change(id) { $0.quadrant = quadrant } }
        }) else { return false }
        focus = nil
        selected = origin == day ? id : nil
        if day == Day.later { showLater = true }
        if origin != day { scrollTarget = id }
        return true
    }

    func nudge(_ id: UUID, by offset: Int) {
        guard let day = plan.day(of:id), let entry = plan.entry(id), !entry.done else { return }
        let rows = day == Day.later ? later : activeEntries.filter {
            (!matrix || $0.quadrant == entry.quadrant) && (matrix || page != today || !$0.isNow)
        }
        guard let from = rows.firstIndex(where:{ $0.id == id }), rows.indices.contains(from+offset) else { return }
        let before = offset < 0 ? from-1 : from+2
        if drop(id,before:rows.indices.contains(before) ? rows[before].id : nil,on:day,quadrant:entry.quadrant) {
            scrollTarget = id
        }
    }

    func remove(_ id: UUID) {
        guard let d = plan.day(of:id) else { return }
        if commit({ $0.pages[d]?.removeAll(where: { $0.id == id }) }) {
            selected = nil
            flash("Task deleted",undoRemoval:true)
        }
    }

    func status(_ deadline: Deadline) -> Deadline.Status? {
        try? deadline.status(at:reference(),in:localZone())
    }

    func approaching(_ deadlines: [Deadline]) -> Deadline.Status? {
        deadlines.compactMap(status).filter { $0.tone != .quiet }.min { $0.cutoff < $1.cutoff }
    }

    var laterDeadline: Deadline.Status? {
        approaching(later.filter(\.open).flatMap { entry in
            [entry.deadline].compactMap { $0 } + entry.subtasks.filter { !$0.done }.compactMap(\.deadline)
        })
    }

    func editDeadline(_ item: Entry, step: Subtask? = nil) {
        let old = step == nil ? item.deadline : step?.deadline
        let initial = old?.day ?? (page < today ? today : page)
        deadlineDraft = DeadlineDraft(parent:item.id,step:step?.id,
            title:step.map { MeetingText($0.title).title } ?? item.meeting.title, original:old,
            date:Day.date(initial) ?? reference(),clock:old?.time ?? "",aoe:old?.aoe ?? false)
        focus = nil
        mode = .deadline
    }

    func closeDeadline() {
        let parent = deadlineDraft.parent
        deadlineDraft = DeadlineDraft()
        mode = .list
        focus = stepParent.map { .subtask($0) }
        DispatchQueue.main.async { [weak self] in self?.scrollTarget = parent }
    }

    func saveDeadline(remove: Bool = false) {
        guard let id = deadlineDraft.parent, let item = plan.entry(id) else {
            flash("Task changed on disk. Reopen it."); return
        }
        do {
            let due = remove ? nil : try deadlineDraft.value()
            _ = try due?.status(at:reference(),in:localZone())
            let step = deadlineDraft.step
            let index = item.subtasks.firstIndex { $0.id == step }
            if step != nil && index == nil { flash("Subtask no longer exists."); return }
            let current = step == nil ? item.deadline : index.flatMap { item.subtasks[$0].deadline }
            guard current == deadlineDraft.original else {
                flash("Deadline changed. Reopen it before saving."); return
            }
            if commit({ plan in
                plan.change(id) { row in
                    if let index { row.subtasks[index].deadline = due }
                    else { row.deadline = due }
                }
            }) { closeDeadline() }
        } catch { flash(error.localizedDescription) }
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
        guard let old = plan.entry(value.id) else { flash("Task changed on disk. Reopen it."); return }
        if old.title != value.title {
            do {
                if let parsed = try Deadline.extract(value.title,today:today,localZone:localZone(),reference:reference()) {
                    value.title = parsed.title
                    value.deadline = parsed.deadline
                }
            } catch { flash(error.localizedDescription); return }
        }
        var instant: Moment?
        if let time = value.time, let day = plan.day(of:value.id), day != Day.later,
           value.time != old.time || value.meeting.links != old.meeting.links {
            do { instant = try Moment.resolve(day:day,time:time,in:localZone()) }
            catch { flash(error.localizedDescription); return }
        }
        if commit({ $0.change(value.id) { $0 = value } }) {
            if let instant { offerCalendar(value,at:instant) }
            draft = Entry("")
            mode = .list
            focus = nil
            scrollTarget = value.id
        }
    }

    func find() { query = ""; mode = .find; focus = .find }

    func reveal(_ item: Entry, on day: String) {
        go(day == Day.later ? today : day)
        if !query.isEmpty && item.subtasks.contains(where:{ $0.title.localizedCaseInsensitiveContains(query) }) {
            expanded.insert(item.id)
        }
        if day == Day.later { showLater = true }
        if item.done { showDone = true }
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
        if calendarBusy { return true }
        if f == .command || f == [.command,.shift] {
            switch key {
            case "0" where f == .command: resize?(.reset); return true
            case "+","=": resize?(.larger); return true
            case "-": resize?(.smaller); return true
            default: break
            }
        }
        if mode == .deadline {
            if code == 53 { closeDeadline(); return true }
            if f == .command && code == 36 { saveDeadline(); return true }
            return false
        }
        if code == 53 {
            if mode == .list && stepParent != nil { cancelStep(); return true }
            if mode == .list && offer != nil { skipCalendar(); return true }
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
            if key == "1" || key == "2" { displayMatrix(key == "2"); return true }
            if key == "f" { find(); return true }
            if key == "n" { selected = nil; focus = .add; return true }
            if key == "," { mode = .settings; focus = nil; return true }
            if key == "z" && (focus == nil || (focus == .add && input.isEmpty) || (stepParent != nil && stepText.isEmpty && focus != .add)) { undo(); return true }
        }
        if focus != nil && !(focus == .add && input.isEmpty && [125,126].contains(code)) { return false }
        if f.isEmpty {
            if [125,126].contains(code) { step(code == 125 ? 1 : -1); return true }
            if code == 36 { focus = .add; selected = nil; return true }
            if code == 49, let id = selected { toggle(id,reduceMotion:NSWorkspace.shared.accessibilityDisplayShouldReduceMotion); return true }
            if code == 123 || code == 124 { go(Day.offset(page,code == 123 ? -1 : 1)); return true }
        }
        if f == .command, let id = selected, let entry = plan.entry(id) {
            switch code {
            case 125,126:
                nudge(id,by:code == 125 ? 1 : -1)
            case 124: move(id,to:Day.offset(page,1))
            case 123: move(id,to:today)
            case 36: beginStep(id)
            case 51: remove(id)
            default:
                if key == "k" { toggleNow(id) }
                else if key == "r" { edit(entry, field:.note) }
                else if key == "e" { edit(entry) }
                else if key == "l" { move(id,to:Day.later) }
                else { return false }
            }
            return true
        }
        return false
    }
}
