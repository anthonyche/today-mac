import Foundation
import ServiceManagement
import TodayCore

// Exercise the settings without adding a login item or changing anyone's Dock.
private final class FakeLoginItem: LoginItem {
    enum Failure: Error { case unavailable }
    var status: SMAppService.Status = .notRegistered
    var nextStatus: SMAppService.Status = .enabled
    var fail = false
    var changes = 0
    func register() throws {
        if fail { throw Failure.unavailable }
        changes += 1
        status = nextStatus
    }
    func unregister() throws {
        if fail { throw Failure.unavailable }
        changes += 1
        status = .notRegistered
    }
}

private final class FakeCalendar: CalendarWriter {
    var requests = 0
    var saved = [CalendarOffer]()
    var fail = false
    var reply: ((Result<Void,Error>) -> Void)?
    func authorize(_ completion: @escaping (Result<Void,Error>) -> Void) {
        requests += 1
        reply = completion
    }
    func save(_ offer: CalendarOffer) throws {
        if fail { throw SystemCalendar.Failure.unavailable }
        saved.append(offer)
    }
}

@main
struct CheckPreferences {
    static func main() {
        let suite = "Today.Tests." + UUID().uuidString
        let defaults = UserDefaults(suiteName:suite)!
        defer { defaults.removePersistentDomain(forName:suite) }
        let login = FakeLoginItem()
        let model = Model(book:nil,defaults:defaults,loginItem:login)
        precondition(!model.showInDock && model.shortcut == .optionSpace)
        var policy = false
        model.applyDock = { policy = $0; return true }
        model.setDock(true)
        precondition(policy && Model(book:nil,defaults:defaults).showInDock)
        model.applyDock = { _ in false }
        model.setDock(false)
        precondition(model.showInDock && defaults.bool(forKey:"showInDock"))
        model.applyDock = { policy = $0; return true }
        model.setDock(false)
        precondition(!policy && !Model(book:nil,defaults:defaults).showInDock)
        precondition(model.shortcut == .optionSpace)
        print("PASS  Dock defaults, persistence and failed policy changes")

        model.refreshLogin()
        precondition(model.loginStatus == .notRegistered && login.changes == 0)
        model.setLogin(true)
        model.setLogin(true)
        precondition(model.loginStatus == .enabled && login.changes == 1)
        model.setLogin(false)
        precondition(model.loginStatus == .notRegistered && login.changes == 2)
        login.nextStatus = .requiresApproval
        model.setLogin(true)
        precondition(model.loginStatus == .requiresApproval)
        login.status = .enabled
        model.refreshLogin()
        precondition(model.loginStatus == .enabled && login.changes == 3)
        print("PASS  Login registration, approval and external changes")

        login.fail = true
        model.setLogin(false)
        precondition(model.loginStatus == .enabled && !model.loginIssue.isEmpty)
        login.status = .notRegistered
        model.setLogin(true)
        precondition(model.loginStatus == .notRegistered && !model.loginIssue.isEmpty)
        login.fail = false
        login.nextStatus = .enabled
        model.setLogin(true)
        precondition(model.loginStatus == .enabled && model.loginIssue.isEmpty)
        print("PASS  Login error recovery")

        checkDrops(defaults)
        checkTasks(defaults)
        checkCalendar(defaults)
    }

    static func checkDrops(_ defaults: UserDefaults) {
        let m = Model(book:nil,now:"2026-12-19",defaults:defaults)
        let a = Entry("First",note:"Keep",subtasks:[Subtask("Done",done:true)])
        let b = Entry("Second"), c = Entry("Third")
        m.plan = Plan([m.today:[a,b,c]])
        precondition(!m.showLater)
        precondition(m.drop(a.id,before:nil,on:Day.later))
        precondition(m.showLater && m.later == [a] && m.todayEntries == [b,c])
        precondition(m.drop(a.id,before:c.id,on:m.today))
        precondition(m.todayEntries == [b,a,c] && m.later.isEmpty)
        precondition(m.drop(b.id,before:c.id,on:m.today))
        precondition(m.todayEntries == [a,b,c])
        m.undo()
        precondition(m.todayEntries == [b,a,c])
        precondition(!m.drop(a.id,before:b.id,on:Day.later) && !m.drop(UUID(),before:nil,on:Day.later))
        m.problem = "Simulated conflict"
        precondition(!m.drop(a.id,before:nil,on:Day.later) && m.todayEntries == [b,a,c])
        print("PASS  Later drops, reverse moves, order, undo and invalid targets")
    }

    static func checkTasks(_ defaults: UserDefaults) {
        let m = Model(book:nil,now:"2026-12-19",defaults:defaults)
        m.input = "Write a paper"
        m.add()
        let id = m.todayEntries[0].id
        m.beginStep(id)
        m.stepText = "Draft"
        m.saveStep()
        m.stepText = "Proofread 3pm"
        m.saveStep()
        m.cancelStep()
        precondition(m.expanded.contains(id) && m.todayEntries[0].subtasks.count == 2 && m.offer == nil)
        let first = m.todayEntries[0].subtasks[0]
        m.changeStep(id,first.id)
        precondition(m.todayEntries[0].completedSteps == 1 && !m.todayEntries[0].done)
        m.beginStep(id,editing:first)
        m.stepText = "Outline"
        m.saveStep()
        precondition(m.todayEntries[0].subtasks.first?.title == "Outline" && m.todayEntries[0].completedSteps == 1)
        m.showSteps(id)
        precondition(!m.expanded.contains(id))
        m.query = "outlin"
        m.reveal(m.todayEntries[0],on:m.today)
        precondition(m.expanded.contains(id))
        m.changeStep(id,first.id,remove:true)
        precondition(m.todayEntries[0].subtasks.count == 1)
        m.undo()
        precondition(m.todayEntries[0].completedSteps == 1)
        m.move(id,to:Day.later)
        precondition(m.later[0].subtasks.count == 2)
        print("PASS  Create, edit, check, fold, find, delete, undo and move subtasks")
    }

    static func checkCalendar(_ defaults: UserDefaults) {
        let calendar = FakeCalendar()
        let m = Model(book:nil,now:"2026-12-19",defaults:defaults,calendar:calendar)
        m.reference = { ISO8601DateFormatter().date(from:"2026-12-19T16:00:00Z")! }
        m.localZone = { TimeZone(identifier:"America/New_York")! }
        for text in ["Write chapter", "Read tomorrow", "Buy later 3pm", "\\Call UK time 3pm"] {
            m.input = text
            m.add()
            precondition(m.offer == nil)
        }
        m.input = "Call Jo UK time 3pm"
        m.add()
        let call = m.todayEntries.last!
        precondition(call.title == "Call Jo" && call.time == "10:00" && m.offer?.minutes == 30)
        m.skipCalendar()
        m.confirmCalendar()
        precondition(m.plan.entry(call.id) == call && calendar.requests == 0)
        m.edit(call)
        m.draft.note = "For my eyes only"
        m.saveEdit()
        precondition(m.offer == nil)
        m.edit(m.plan.entry(call.id)!)
        m.editTime = "11:00"
        m.saveEdit()
        precondition(m.offer?.moment.time == "11:00" && calendar.requests == 0)
        print("PASS  Untimed tasks, skipping, local notes and explicit time edits")

        m.confirmCalendar()
        m.confirmCalendar()
        precondition(m.calendarBusy && calendar.requests == 1 && calendar.saved.isEmpty)
        calendar.reply?(.failure(SystemCalendar.Failure.denied))
        precondition(!m.calendarBusy && !m.calendarError.isEmpty && calendar.saved.isEmpty)
        precondition(m.plan.entry(call.id)?.time == "11:00")
        calendar.fail = true
        m.confirmCalendar()
        calendar.reply?(.success(()))
        precondition(!m.calendarBusy && !m.calendarError.isEmpty && calendar.saved.isEmpty)
        calendar.fail = false
        m.offer?.minutes = 45
        m.confirmCalendar()
        calendar.reply?(.success(()))
        calendar.reply?(.success(()))
        precondition(m.offer == nil && calendar.saved.count == 1)
        let event = calendar.saved[0]
        precondition(event.title == "Call Jo" && event.end.timeIntervalSince(event.moment.start) == 2700)
        precondition(event.moment.start == ISO8601DateFormatter().date(from:"2026-12-19T16:00:00Z")!)
        m.offerCalendar(m.plan.entry(call.id)!)
        precondition(m.offer == nil)
        print("PASS  Denial, no writable calendar, retry, duration and duplicate protection")

        m.input = "Morning call 2026-12-20 UK time 01:30"
        m.add()
        precondition(m.offer?.moment.day == m.today && m.offer?.moment.time == "20:30")
        m.confirmCalendar()
        m.undo()
        calendar.reply?(.success(()))
        precondition(calendar.saved.count == 1 && m.offer == nil && !m.calendarBusy)
        m.input = "Meeting 2027-03-28 UK time 01:30"
        m.add()
        precondition(m.offer == nil && !m.input.isEmpty && m.plan.search("Meeting").isEmpty)
        m.input = "Call Jo tomorrow UK time 3pm"
        m.add()
        m.confirmCalendar()
        calendar.reply?(.success(()))
        precondition(calendar.saved.count == 2 && calendar.saved.last?.moment.start == ISO8601DateFormatter().date(from:"2026-12-20T15:00:00Z")!)
        print("PASS  Cross-day consent, stale requests, invalid times and UK event instant")
    }
}
