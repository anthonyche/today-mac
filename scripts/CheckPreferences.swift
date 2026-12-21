import Foundation
import EventKit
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

        checkRemoval(defaults)
        checkDrops(defaults)
        checkTasks(defaults)
        checkCalendar(defaults)
        checkStepCalendar(defaults)
        checkMeetings(defaults)
        checkPlanning(defaults)
        checkWindow(defaults)
        checkDeadlines(defaults)
        checkAoE(defaults)
        checkLocalAppointments(defaults)
        checkNaturalInput(defaults)
    }

    static func checkNaturalInput(_ defaults: UserDefaults) {
        let calendar = FakeCalendar()
        let m = Model(book:nil,now:"2026-12-19",defaults:defaults,calendar:calendar)
        m.localZone = { TimeZone(identifier:"America/New_York")! }
        m.reference = { ISO8601DateFormatter().date(from:"2026-12-19T20:00:00Z")! }
        m.input = "Submit paper due Friday"
        m.add()
        let paper = m.todayEntries[0]
        precondition(paper.title == "Submit paper" && paper.deadline?.day == "2026-12-25")
        precondition(m.offer == nil && m.input.isEmpty)
        m.beginStep(paper.id)
        for text in ["Run experiments by Wed","Revise by EOD", "下周五下午三点半前交稿"] {
            m.stepText = text
            m.saveStep()
            precondition(m.offer == nil && m.stepText.isEmpty)
        }
        let steps = m.todayEntries[0].subtasks
        precondition(steps.map(\.title) == ["Run experiments","Revise","交稿"])
        precondition(steps.compactMap(\.deadline).map(\.day) == ["2026-12-23","2026-12-19","2026-12-25"])
        precondition(steps.last?.deadline?.time == "15:30" && m.todayEntries[0].time == nil)
        m.beginStep(paper.id,editing:steps[0])
        m.stepText = "Run experiments by noon on Thurs"
        m.saveStep()
        precondition(m.todayEntries[0].subtasks[0].deadline?.time == "12:00")
        precondition(m.todayEntries[0].subtasks[0].deadline?.day == "2026-12-24")
        precondition(m.todayEntries[0].deadline == paper.deadline && m.offer == nil)
        m.edit(m.todayEntries[0])
        m.draft.title = "Submit paper due Fri 11:59 p.m. AoE"
        m.saveEdit()
        precondition(m.todayEntries[0].deadline?.aoe == true && m.todayEntries[0].deadline?.time == "23:59")
        precondition(m.offer == nil && calendar.requests == 0)
        print("PASS  Natural deadlines on new and edited tasks and steps without Calendar prompts")

        m.beginStep(paper.id)
        m.stepText = "Call Jo Fri at noon UK time due Friday 23:59 AoE"
        m.saveStep()
        let step = m.todayEntries[0].subtasks.last!
        precondition(m.offer?.title == "Call Jo" && m.offer?.moment.time == "07:00")
        precondition(m.offer?.moment.day == "2026-12-25" && step.deadline?.aoe == true)
        precondition(step.title.contains("2026-12-25") && !step.title.contains("due"))
        m.skipCalendar()
        m.reference = { ISO8601DateFormatter().date(from:"2027-01-03T12:00:00Z")! }
        m.offerStepCalendar(step,under:paper.id)
        precondition(m.offer?.moment.day == "2026-12-25" && calendar.requests == 0)
        m.skipCalendar()
        let saved = m.plan
        m.input = "Discuss due Friday afternoon"
        m.add()
        precondition(m.plan == saved && !m.input.isEmpty && m.offer == nil)
        print("PASS  Timed steps keep their date on reopening and ambiguous input preserves drafts")
    }

    static func checkDeadlines(_ defaults: UserDefaults) {
        let calendar = FakeCalendar()
        let m = Model(book:nil,now:"2026-12-19",defaults:defaults,calendar:calendar)
        m.localZone = { TimeZone(identifier:"America/New_York")! }
        m.reference = { ISO8601DateFormatter().date(from:"2026-12-19T20:00:00Z")! }
        m.input = "Submit paper due Jan 10 23:59 AoE"
        m.add()
        let task = m.todayEntries[0]
        let id = task.id
        precondition(m.offer == nil && task.time == nil && task.title == "Submit paper")
        precondition(m.status(task.deadline!)?.label == "Jan 11 · 06:59 · 23 days left")
        m.toggleNow(id)
        m.beginStep(id)
        m.stepText = "Revise Figure 3 due tomorrow"
        m.saveStep()
        let first = m.todayEntries[0].subtasks[0]
        precondition(first.title == "Revise Figure 3" && first.deadline?.day == "2026-12-20")
        precondition(m.offer == nil && calendar.requests == 0)
        m.beginStep(id,editing:first)
        m.stepText = "Rerun baseline"
        m.saveStep()
        precondition(m.todayEntries[0].subtasks[0].deadline == first.deadline)
        m.editDeadline(m.todayEntries[0],step:m.todayEntries[0].subtasks[0])
        m.deadlineDraft.aoe = true
        m.deadlineDraft.clock = "23:59"
        m.saveDeadline()
        let updated = m.todayEntries[0]
        precondition(updated.deadline == task.deadline && updated.isNow)
        precondition(m.status(updated.subtasks[0].deadline!)?.localDay == "2026-12-21")
        m.editDeadline(updated)
        precondition(m.deadlineDraft.clock == "23:59" && m.deadlineDraft.aoe)
        m.saveDeadline(remove:true)
        precondition(m.todayEntries[0].deadline == nil && m.todayEntries[0].subtasks == updated.subtasks)
        m.undo()
        precondition(m.todayEntries[0].deadline == updated.deadline)
        print("PASS  Independent task and subtask deadlines, rename, edit, remove and undo")

        m.move(id,to:Day.later)
        precondition(m.laterDeadline?.days == 2 && m.later[0].deadline == task.deadline)
        m.changeStep(id,first.id)
        precondition(m.laterDeadline == nil)
        m.changeStep(id,first.id)
        m.move(id,to:m.today)
        m.editDeadline(m.todayEntries[0],step:m.todayEntries[0].subtasks[0])
        m.plan.change(id) { $0.subtasks[0].deadline = nil }
        m.saveDeadline()
        precondition(m.mode == .deadline && m.todayEntries[0].subtasks[0].deadline == nil)
        m.closeDeadline()
        m.edit(m.todayEntries[0],field:.note)
        m.draft.note = "Check the outlier in Figure 3."
        m.saveEdit()
        precondition(m.todayEntries[0].deadline == task.deadline)
        print("PASS  Later, completion, changed deadlines and pickup notes")

        m.input = "Call Jo at 3 pm UK time due Jan 10 23:59 AoE https://zoom.us/j/123456789"
        m.add()
        precondition(m.offer?.moment.time == "10:00" && m.offer?.title == "Call Jo")
        precondition(m.todayEntries.last?.deadline == task.deadline && m.offer?.links.count == 1)
        m.skipCalendar()
        m.beginStep(id)
        m.stepText = "Check results at 3 pm UK time due Jan 10 23:59 AoE"
        m.saveStep()
        precondition(m.offer?.moment.time == "10:00" && m.offer?.title == "Check results")
        precondition(m.todayEntries[0].subtasks.last?.deadline == task.deadline && calendar.requests == 0)
        m.skipCalendar()
        m.offerStepCalendar(m.todayEntries[0].subtasks.last!,under:id)
        precondition(m.offer?.moment.time == "10:00" && calendar.requests == 0 && calendar.saved.isEmpty)
        print("PASS  Only scheduled clocks produce Calendar offers, with independent deadlines and links")
    }

    static func checkLocalAppointments(_ defaults: UserDefaults) {
        let calendar = FakeCalendar()
        let m = Model(book:nil,now:"2026-12-21",defaults:defaults,calendar:calendar)
        m.localZone = { TimeZone(identifier:"America/Los_Angeles")! }
        m.reference = { ISO8601DateFormatter().date(from:"2026-12-21T18:00:00Z")! }
        let text = "12/22下午一点半开会"
        m.input = text + "（Atlantis Time）"
        m.add()
        let item = m.plan.pages["2026-12-22"]!.last!
        precondition(item.title == "开会（Atlantis Time）" && item.time == "13:30")
        precondition(m.input.isEmpty && m.offer?.moment.time == "13:30")
        m.skipCalendar()
        m.input = "Plans"
        m.add()
        let parent = m.todayEntries.last!
        for (zone,time) in [("（NewYork Time）","10:30"),("","13:30"),("（Atlantis Time）","13:30")] {
            m.beginStep(parent.id)
            m.stepText = text + zone
            m.saveStep()
            let step = m.plan.entry(parent.id)!.subtasks.last!
            precondition(m.offer?.moment.day == "2026-12-22" && m.offer?.moment.time == time)
            let start = m.offer!.moment.start
            m.skipCalendar()
            m.offerStepCalendar(step,under:parent.id)
            precondition(m.offer?.moment.start == start)
            m.skipCalendar()
        }
        precondition(calendar.requests == 0 && calendar.saved.isEmpty)
        print("PASS  Local fallback saves tasks and steps without writing to Calendar")
    }

    static func checkAoE(_ defaults: UserDefaults) {
        let calendar = FakeCalendar()
        let m = Model(book:nil,now:"2026-12-19",defaults:defaults,calendar:calendar)
        m.localZone = { TimeZone(identifier:"America/New_York")! }
        m.reference = { ISO8601DateFormatter().date(from:"2026-12-19T09:00:00Z")! }
        m.input = "Paper due Jan 10 23:59 (AoE)"
        m.add()
        let paper = m.todayEntries[0]
        m.beginStep(paper.id)
        m.stepText = "Review due Jan 10 23:59 AoE time"
        m.saveStep()
        let step = m.todayEntries[0].subtasks[0]
        precondition(step.deadline == paper.deadline && m.offer == nil)
        precondition(m.status(step.deadline!)?.localTime == "06:59")
        m.stepText = "Call today 23:59 AoE time"
        m.saveStep()
        let call = m.todayEntries[0].subtasks[1]
        let instant = ISO8601DateFormatter().date(from:"2026-12-19T11:59:00Z")!
        precondition(m.offer?.moment.start == instant && m.offer?.moment.time == "06:59")
        m.skipCalendar()
        m.reference = { ISO8601DateFormatter().date(from:"2026-12-19T15:00:00Z")! }
        m.offerStepCalendar(call,under:paper.id)
        precondition(m.offer?.moment.start == instant)
        m.skipCalendar()
        m.input = "Call Jan 10 23:59 AoE"
        m.add()
        precondition(m.offer?.moment.start == m.status(paper.deadline!)?.cutoff)
        precondition(m.offer?.moment.day == "2027-01-11" && m.offer?.moment.time == "06:59")
        precondition(calendar.requests == 0 && calendar.saved.isEmpty)
        print("PASS  AoE on tasks and steps, reopening after AoE midnight and Calendar consent")
    }

    static func checkWindow(_ defaults: UserDefaults) {
        let m = Model(book:nil,defaults:defaults)
        precondition(m.keepOpen && m.panelSize == PanelLayout.standard)
        m.setKeepOpen(false)
        let userSize = CGSize(width:782,height:643)
        m.rememberSize(userSize)
        let reopened = Model(book:nil,defaults:defaults)
        precondition(!reopened.keepOpen && reopened.panelSize == userSize)
        reopened.setKeepOpen(true)
        reopened.rememberSize(PanelLayout.standard)
        precondition(m.panelSize == PanelLayout.standard && defaults.object(forKey:"panelSize") == nil)
        defaults.set([-5.0,220.0],forKey:"panelSize")
        precondition(m.panelSize == PanelLayout.standard)
        defaults.removeObject(forKey:"panelSize")
        print("PASS  Keep Open, remembered panel dimensions, reset and invalid defaults")

        for area in [CGRect(x:0,y:65,width:1512,height:889),CGRect(x:-2034,y:-500,width:1920,height:1056),
                     CGRect(x:320,y:1250,width:640,height:490),CGRect(x:0,y:-122,width:430,height:366)] {
            for size in [PanelLayout.minimum, userSize, CGSize(width:8000,height:6000), .zero] {
                let f = PanelLayout.centered(size,in:area)
                precondition(area.insetBy(dx:15,dy:15).contains(f))
                precondition(abs(f.midX-area.midX) <= 0.5 && abs(f.midY-area.midY) <= 0.5)
                precondition(PanelLayout.centered(f.size,in:area) == f)
            }
        }
        print("PASS  Centering and clamping on small, offset and secondary screens")

        let screen = CGRect(x:-1440,y:24,width:1440,height:900)
        for x: CGFloat in [-1,0,1] {
            for y: CGFloat in [-1,0,1] where x != 0 || y != 0 {
                let start = CGPoint(x:-600,y:400)
                let drag = PanelLayout.Drag(start:start,size:PanelLayout.standard,area:screen,direction:CGVector(dx:x,dy:y))
                let enlarged = drag.frame(at:CGPoint(x:start.x+x*20,y:start.y+y*12))
                precondition(enlarged.width == 528+40*abs(x) && enlarged.height == 564+24*abs(y))
                precondition(enlarged.midX == screen.midX && enlarged.midY == screen.midY)
                let reduced = drag.frame(at:CGPoint(x:start.x-x*600,y:start.y-y*600))
                precondition(reduced.width == (x == 0 ? 528 : PanelLayout.minimum.width))
                precondition(reduced.height == (y == 0 ? 564 : PanelLayout.minimum.height))
                precondition(drag.frame(at:start).size == PanelLayout.standard)
            }
        }
        print("PASS  Symmetric dragging from all edges and corners, including past center")
    }

    static func checkRemoval(_ defaults: UserDefaults) {
        let m = Model(book:nil,now:"2026-12-19",defaults:defaults)
        let step = Subtask("Check the map",done:true)
        let task = Entry("Travel",time:"15:00",note:"Keep this note",subtasks:[step])
        let saved = Entry("Saved for later",done:true)
        let original = Plan([m.today:[task],Day.later:[saved]])
        m.plan = original
        m.showLater = true
        m.offerCalendar(task)
        precondition(m.offer != nil)
        m.remove(task.id)
        precondition(m.todayEntries.isEmpty && m.offer == nil && m.canUndoRemoval && m.later == [saved])
        m.undo()
        precondition(!m.canUndoRemoval && m.plan == original)
        m.showSteps(task.id)
        m.changeStep(task.id,step.id,remove:true)
        precondition(m.todayEntries.first?.subtasks == [] && m.canUndoRemoval)
        m.undo()
        precondition(m.plan == original && m.expanded.contains(task.id))
        m.remove(saved.id)
        precondition(m.later.isEmpty && m.canUndoRemoval)
        m.undo()
        precondition(m.plan == original)
        print("PASS  Delete and restore a full task, its last subtask and a completed Later item")

        m.beginStep(task.id)
        m.stepText = "Unsaved text"
        m.beginStep(task.id)
        precondition(m.stepText == "Unsaved text")
        m.cancelStep()
        m.remove(saved.id)
        m.toggle(task.id)
        precondition(!m.canUndoRemoval && m.notice.isEmpty)
        m.undo()
        m.undo()
        precondition(m.plan == original)
        m.problem = "Simulated conflict"
        m.remove(task.id)
        precondition(m.plan == original && !m.canUndoRemoval)
        print("PASS  Preserve drafts, clear stale Undo and respect notebook conflicts")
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
        precondition(m.offer?.title == "Proofread" && m.offer?.moment.time == "15:00")
        m.skipCalendar()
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

    static func checkStepCalendar(_ defaults: UserDefaults) {
        let calendar = FakeCalendar()
        let m = Model(book:nil,now:"2026-12-19",defaults:defaults,calendar:calendar)
        m.reference = { ISO8601DateFormatter().date(from:"2026-12-19T20:00:00Z")! }
        m.localZone = { TimeZone(identifier:"America/New_York")! }
        let text = "write a letter at 3 pm UK time"
        let base = Entry("Application",note:"Private note",subtasks:[Subtask(text)])
        let id = base.id
        m.plan = Plan([m.today:[base]])
        let old = base.subtasks[0]
        let original = m.plan
        m.offerStepCalendar(old,under:id)
        precondition(m.offer?.title == "write a letter" && m.offer?.moment.time == "10:00")
        precondition(m.offer?.moment.day == m.today && m.offer?.step?.parent == id && m.offer?.id == old.id)
        precondition(m.plan == original && calendar.requests == 0)
        m.skipCalendar()
        precondition(m.offer == nil && calendar.requests == 0)
        print("PASS  Existing plain-text subtasks can be scheduled without rewriting Markdown")

        m.beginStep(id)
        m.stepText = text
        precondition(m.stepCapture(text,on:m.today)?.preview?.contains("15:00 London") == true)
        m.saveStep()
        let saved = m.todayEntries[0].subtasks[1]
        precondition(m.stepParent == nil && m.offer?.id == saved.id && m.offer?.moment.time == "10:00")
        precondition(m.offer?.moment.start == ISO8601DateFormatter().date(from:"2026-12-19T15:00:00Z")!)
        precondition(m.offer!.moment.start < m.reference() && calendar.requests == 0)
        m.confirmCalendar()
        calendar.reply?(.failure(SystemCalendar.Failure.denied))
        precondition(m.offer?.id == saved.id && calendar.saved.isEmpty && !m.calendarError.isEmpty)
        m.confirmCalendar()
        m.confirmCalendar()
        precondition(calendar.requests == 2)
        calendar.reply?(.success(()))
        precondition(calendar.saved.count == 1 && calendar.saved[0].title == "write a letter")
        m.offerStepCalendar(saved,under:id)
        precondition(m.offer == nil)
        print("PASS  Timed subtask previews, separate consent, denial, retry and duplicate prevention")

        m.beginStep(id,editing:saved)
        m.stepText = "write a letter tomorrow at 3 pm UK time"
        m.saveStep()
        precondition(m.offer?.moment.day == "2026-12-20" && m.offer?.moment.time == "10:00")
        let edited = m.todayEntries[0].subtasks[1]
        precondition(edited.id == saved.id && edited.title.contains("2026-12-20"))
        let reopened = try! Markdown.decode(Markdown.encode(m.todayEntries,day:m.today),day:m.today)
        let capture = Capture(reopened[0].subtasks[1].title,on:m.today,today:"2026-12-22",localZone:m.localZone())
        precondition(capture?.moment == m.offer?.moment && capture?.entry.title == "write a letter")
        m.confirmCalendar()
        m.changeStep(id,saved.id,remove:true)
        calendar.reply?(.success(()))
        precondition(calendar.saved.count == 1 && m.offer == nil)
        m.offerStepCalendar(old,under:id)
        m.move(id,to:Day.offset(m.today,1))
        precondition(m.offer == nil)
        print("PASS  Subtask edits, stable dates after reload and stale consent invalidation")

        m.move(id,to:m.today)
        m.beginStep(id)
        m.stepText = "Call UK time 01:30"
        m.saveStep()
        precondition(m.offer?.moment.day == "2026-12-18" && m.offer?.moment.time == "20:30")
        precondition(m.plan.day(of:id) == "2026-12-19")
        m.skipCalendar()
        m.beginStep(id)
        m.stepText = "Call 2027-03-28 UK time 01:30"
        m.saveStep()
        precondition(m.offer == nil && !m.stepText.isEmpty && m.todayEntries[0].subtasks.count == 2)
        m.stepText = "\\" + text
        m.saveStep()
        precondition(m.offer == nil && m.todayEntries[0].subtasks.count == 3)
        m.cancelStep()
        m.move(id,to:Day.later)
        m.beginStep(id)
        m.stepText = "Call 9am"
        m.saveStep()
        precondition(m.offer == nil)
        m.stepText = "Call tomorrow 9am"
        m.saveStep()
        precondition(m.offer?.moment.day == "2026-12-20" && m.plan.day(of:id) == Day.later)
        print("PASS  Subtask midnight rollover, DST gaps, literal titles and Later")
    }

    static func checkPlanning(_ defaults: UserDefaults) {
        let m = Model(book:nil,now:"2026-12-19",defaults:defaults)
        let a = Entry("Ask Jo"), b = Entry("Proofread"), step = Subtask("Read first page")
        let c = Entry("Meet https://zoom.us/j/123456789",time:"13:00",subtasks:[step])
        let d = Entry("Lemons")
        m.plan = Plan([m.today:[a,b,c],Day.later:[d]])
        precondition(!m.matrix && m.visible == [a,b,c])
        m.prioritize(a.id,.urgent)
        m.toggleNow(c.id)
        precondition(m.visible.first?.id == c.id)
        m.displayMatrix(true)
        precondition(m.visible.map(\.id) == [b.id,c.id,a.id])
        precondition(m.drop(c.id,before:nil,on:m.page,quadrant:.both))
        precondition(m.plan.entry(c.id)?.isNow == true && m.plan.entry(c.id)?.subtasks == [step])
        precondition(m.plan.entry(c.id)?.time == "13:00" && m.plan.entry(c.id)?.title == c.title)
        precondition(!m.drop(b.id,before:c.id,on:m.page,quadrant:.urgent))
        let before = m.plan
        precondition(m.drop(d.id,before:c.id,on:m.page,quadrant:.both))
        precondition(m.later.isEmpty && m.visible.map(\.id) == [b.id,d.id,c.id,a.id])
        m.nudge(d.id,by:1)
        precondition(m.visible.map(\.id) == [b.id,c.id,d.id,a.id])
        m.undo()
        m.undo()
        precondition(m.plan == before)
        precondition(m.drop(c.id,before:nil,on:Day.later))
        precondition(m.later.last?.quadrant == .both && m.later.last?.isNow == false)
        m.undo()
        precondition(m.plan == before)
        print("PASS  List, matrix, priorities, Later and atomic Undo")

        m.displayMatrix(false)
        m.toggle(c.id)
        precondition(m.plan.entry(c.id)?.done == true && m.activeEntries.first?.id == c.id)
        precondition(m.doneEntries.isEmpty)
        m.undo()
        precondition(m.settling.isEmpty && m.plan == before)
        m.toggle(a.id)
        m.toggle(a.id)
        precondition(m.settling.isEmpty && m.plan.entry(a.id)?.done == false)
        m.toggle(c.id)
        m.toggle(a.id)
        RunLoop.main.run(until:Date().addingTimeInterval(0.65))
        precondition(m.settling.isEmpty && m.doneEntries.map(\.id) == [a.id,c.id])
        precondition(m.activeEntries == [b] && m.plan.entry(c.id)?.isNow == false)
        m.toggleDoneSection()
        precondition(m.visible == [b,d] && m.selected == nil)
        m.toggleDoneSection()
        m.toggle(c.id)
        precondition(m.activeEntries.last?.quadrant == .both && m.doneEntries.count == 1)
        m.changeStep(c.id,step.id)
        precondition(m.plan.entry(c.id)?.completedSteps == 1 && m.doneEntries.count == 1)
        print("PASS  Delayed regrouping, undo, reopening and subtask independence")

        m.displayMatrix(true)
        m.toggleDoneSection()
        m.toggle(b.id,reduceMotion:true)
        precondition(m.settling.isEmpty && m.selected == nil && m.doneEntries.first?.id == b.id)
        m.toggle(c.id)
        m.go(Day.offset(m.today,1))
        precondition(m.settling.isEmpty && m.doneEntries.isEmpty)
        m.go(m.today)
        precondition(m.doneEntries.count == 3)
        m.input = "Water plants"
        m.add()
        precondition(m.activeEntries.count == 1 && m.activeEntries.first?.quadrant == nil)
        m.problem = "Notebook unavailable"
        m.toggle(m.activeEntries[0].id)
        precondition(m.settling.isEmpty && m.activeEntries.first?.open == true)
        print("PASS  Reduced motion, date changes, unsorted capture and failed edits")
    }

    static func checkMeetings(_ defaults: UserDefaults) {
        let calendar = FakeCalendar()
        let m = Model(book:nil,now:"2026-12-19",defaults:defaults,calendar:calendar)
        m.reference = { ISO8601DateFormatter().date(from:"2026-12-19T16:00:00Z")! }
        m.localZone = { TimeZone(identifier:"America/New_York")! }
        let zoom = "https://zoom.us/j/00000000000?pwd=sample%2Bcode%3D"
        let meet = "https://meet.google.com/abc-defg-hij"
        let teams = "https://teams.microsoft.com/meet/000000?p=sample"
        var opened = [String]()
        m.openMeeting = { opened.append($0.absoluteString); return true }
        m.input = "Proof 2pm " + zoom
        m.add()
        let parent = m.todayEntries[0]
        precondition(m.offer?.title == "Proof" && m.offer?.eventURL == nil && m.offer?.includeLink == false)
        precondition(opened.isEmpty && calendar.requests == 0)
        m.join(parent.meeting.links[0])
        precondition(opened == [zoom] && calendar.requests == 0)
        m.offer?.includeLink = true
        m.skipCalendar()
        m.offerCalendar(parent)
        precondition(m.offer?.includeLink == false)
        m.confirmCalendar()
        calendar.reply?(.success(()))
        precondition(calendar.saved.count == 1 && calendar.saved[0].eventURL == nil && calendar.saved[0].title == "Proof")
        print("PASS  Only Join opens a meeting, Calendar leaves the link out by default")

        m.beginStep(parent.id)
        m.stepText = "Call Jo tomorrow at 3 pm UK time " + meet
        m.saveStep()
        let child = m.todayEntries[0].subtasks[0]
        precondition(m.offer?.title == "Call Jo" && m.offer?.moment.time == "10:00")
        precondition(m.offer?.links.count == 1 && m.offer?.eventURL == nil && child.title.contains(meet))
        m.join(m.offer!.links[0])
        m.offer?.includeLink = true
        m.confirmCalendar()
        calendar.reply?(.success(()))
        precondition(calendar.saved.count == 2 && calendar.saved[1].eventURL?.absoluteString == meet)
        precondition(opened == [zoom,meet])
        m.beginStep(parent.id)
        m.stepText = "Prepare agenda 9am"
        m.saveStep()
        precondition(m.offer?.links.isEmpty == true && m.offer?.eventURL == nil && m.offer?.includeLink == false)
        m.skipCalendar()
        print("PASS  Subtask invitations retain the local time and never inherit a parent link or consent")

        m.input = "Team sync 4pm " + teams
        m.add()
        let sync = m.todayEntries[1]
        m.edit(sync)
        m.draft.note = "Private note " + zoom
        m.saveEdit()
        precondition(m.offer?.title == "Team sync" && m.offer?.links.count == 2 && m.offer?.eventURL == nil)
        m.offer?.includeLink = true
        precondition(m.offer?.eventURL?.absoluteString == teams)
        m.offer?.linkIndex = 1
        m.confirmCalendar()
        calendar.reply?(.success(()))
        precondition(calendar.saved.count == 3 && calendar.saved.last?.eventURL?.absoluteString == zoom)
        m.input = "Review 5pm " + meet
        m.add()
        precondition(m.offer?.includeLink == false)
        m.offer?.includeLink = true
        m.confirmCalendar()
        m.plan.change(m.todayEntries.last!.id) { $0.title = "Review " + teams }
        calendar.reply?(.success(()))
        precondition(calendar.saved.count == 3 && opened == [zoom,meet])
        print("PASS  Link selection, task note privacy and consent invalidation after URL edits")

        // Exercise the production EventKit mapping without calling authorize or save.
        let store = EKEventStore()
        for (i, expected) in [nil,meet,zoom].enumerated() {
            let offer = calendar.saved[i]
            let event = SystemCalendar.makeEvent(offer,in:store)
            precondition(event.url?.absoluteString == expected && event.notes == nil)
            precondition(event.title == offer.title && !event.title.contains("https://"))
            precondition(event.startDate == offer.moment.start && event.endDate == offer.end)
        }
        print("PASS  Unsaved EventKit drafts carry only the confirmed URL, title and time")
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
