import Foundation
#if STANDALONE
class TestCase { func tearDown() {} }
#else
import XCTest
@testable import TodayCore
typealias TestCase = XCTestCase
#endif

final class TodayTests: TestCase {
    let now = "2026-12-19"
    let old = "2026-12-18"
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    override func tearDown() { try? FileManager.default.removeItem(at:root) }

    func capture(_ s:String) -> Capture? { Capture(s,on:now,today:now) }

    func testWeekdayDeadlines() throws {
        let fri = "2026-12-25"
        for hint in ["due Friday","due fri.","DUE FRI", "due: Friday","due on Fri", "due by Friday",
                     "due this Friday","by Friday","deadline: Fri","DDL Fri","due next Fri"] {
            let v = capture("Send " + hint)!
            XCTAssertNil(v.issue)
            XCTAssertEqual(v.entry.title,"Send")
            XCTAssertEqual(v.entry.deadline?.day,fri)
            XCTAssertEqual(v.day,now)
            XCTAssertNil(v.moment)
        }
        let sameDay = Capture("Send due Friday",on:"2026-12-28",today:fri)!
        XCTAssertEqual(sameDay.day,"2026-12-28")
        XCTAssertEqual(sameDay.entry.deadline?.day,fri)
        XCTAssertEqual(Capture("Send due next Friday",on:fri,today:fri)?.entry.deadline?.day,"2027-01-01")
        for (i,name) in ["Sat","Sun","Mon","Tues","Wed","Thurs","Fri"].enumerated() {
            XCTAssertEqual(capture("Read by " + name)?.entry.deadline?.day,Day.offset(now,i))
        }
        let aoe = ny("Send due Fri, 11:59 p.m. AoE",at:"2026-12-19T09:00:00Z")
        XCTAssertEqual(aoe.entry.deadline,try Deadline(day:old,time:"23:59",aoe:true))
        XCTAssertNil(aoe.moment)
        XCTAssertEqual(ny("Call Sunday 2pm UK time",at:"2026-12-20T02:00:00Z").day,"2026-12-20")
    }

    func testCutoffWordOrder() throws {
        for suffix in ["due Friday at 5 pm", "by Fri 17:00", "due Fri by 5 p.m.", "Friday by 5pm",
                       "by 5pm Friday", "by 5 pm on Friday", "due 5pm on Fri"] {
            let v = ny("Review " + suffix)
            XCTAssertEqual(v.entry.title,"Review")
            XCTAssertEqual(v.entry.deadline,try Deadline(day:"2026-12-25",time:"17:00"))
            XCTAssertNil(v.moment)
            XCTAssertNil(v.entry.time)
        }
        for hint in ["due tonight","due EOD","by end of day","by the end of the day"] {
            let v = capture("Read " + hint)!
            XCTAssertEqual(v.entry.deadline,try Deadline(day:now))
            XCTAssertNil(v.moment)
        }
        XCTAssertEqual(capture("Read by EOD Friday")?.entry.deadline?.day,"2026-12-25")
        XCTAssertEqual(capture("Read Friday by EOD")?.entry.deadline?.day,"2026-12-25")
        XCTAssertEqual(capture("Read due at noon")?.entry.deadline?.time,"12:00")
        XCTAssertEqual(capture("Read tomorrow by noon")?.entry.deadline?.day,"2026-12-20")
        let both = ny("Call Jo on Fri at 3 p.m. UK time due Friday 23:59 AoE https://zoom.us/j/123456789")
        XCTAssertNil(both.issue)
        XCTAssertEqual(both.day,"2026-12-25")
        XCTAssertEqual(both.entry.time,"10:00")
        XCTAssertEqual(both.entry.meeting.title,"Call Jo")
        XCTAssertEqual(both.entry.meeting.links.count,1)
        XCTAssertEqual(both.entry.deadline,try Deadline(day:"2026-12-25",time:"23:59",aoe:true))
    }

    func testRelativeAndWrittenDates() throws {
        for (hint,day) in [("in 3 days","2026-12-22"),("in a week","2026-12-26"),
                           ("in two weeks","2027-01-02"),("tmrw","2026-12-20"),
                           ("day after tomorrow","2026-12-21"),("Jan 10th, 2027","2027-01-10"),
                           ("10 Jan","2027-01-10"),("1st Feb 2027","2027-02-01"),
                           ("February 29th","2028-02-29")] {
            let v = capture("Write due " + hint)!
            XCTAssertEqual(v.entry.deadline?.day,day)
            XCTAssertNil(v.issue)
            let work = capture("Write " + hint)!
            XCTAssertEqual(work.day,day)
            XCTAssertEqual(work.entry.title,"Write")
            XCTAssertNil(work.entry.deadline)
        }
        XCTAssertEqual(capture("Write on Friday")?.day,"2026-12-25")
        XCTAssertEqual(capture("Write tomorrow due Fri")?.day,"2026-12-20")
        XCTAssertEqual(ny("Call Jo at noon on Fri").entry.time,"12:00")
        XCTAssertEqual(ny("Call Jo at noon on Fri").day,"2026-12-25")
        XCTAssertEqual(ny("Call Jo at noon UK time").entry.time,"07:00")
        XCTAssertEqual(ny("Call Jo 3 p.m. on Fri").day,"2026-12-25")
    }

    func testChinesePhrases() throws {
        let tuesday = "2027-01-12"
        for (hint,day) in [("周五截止","2027-01-15"),("截止星期五","2027-01-15"),("下周五截止","2027-01-22"),
                           ("截止到下星期五","2027-01-22"),("本周一截止","2027-01-11"),
                           ("这周日截止","2027-01-17"),("三天后截止","2027-01-15"),("两周后截止","2027-01-26")] {
            let v = Capture("交稿" + hint,on:tuesday,today:tuesday)!
            XCTAssertNil(v.issue)
            XCTAssertEqual(v.entry.title,"交稿")
            XCTAssertEqual(v.entry.deadline?.day,day)
        }
        for text in ["交稿下周五下午三点半截止","交稿 截止时间：下周五下午3点30分","下周五下午三点半前交稿","交稿 周五15：30之前"] {
            let v = capture(text)!
            XCTAssertEqual(v.entry.title,"交稿")
            XCTAssertEqual(v.entry.deadline,try Deadline(day:"2026-12-25",time:"15:30"))
            XCTAssertNil(v.moment)
        }
        XCTAssertEqual(capture("写摘要 明天 1月10号截止")?.day,"2026-12-20")
        XCTAssertEqual(capture("交稿1月10号晚上11点59分截止")?.entry.deadline?.time,"23:59")
        XCTAssertEqual(capture("周五中午前交稿")?.entry.deadline?.time,"12:00")
        XCTAssertEqual(capture("周五开会")?.day,"2026-12-25")
        XCTAssertEqual(capture("3天后交稿")?.entry.title,"交稿")
        XCTAssertEqual(capture("明天上午9点开会")?.entry.title,"开会")
        XCTAssertEqual(ny("开会周五下午三点半").entry.time,"15:30")
        XCTAssertEqual(ny("开会明天英国时间下午三点").entry.time,"10:00")
    }

    func testLiteralAndInvalidPhrases() {
        for title in ["Do due diligence", "Reschedule due to rain","Prepare for Black Friday",
                      "Pay by credit card", "Stand by me", "Book by May","Review by 2 people",
                      "Walk by the river", "Sort by this column","Read High Noon","Prepare for noon seminar",
                      "Friday afternoon","Review the deadline","Fix the weekly report"] {
            let v = capture(title)!
            XCTAssertNil(v.issue)
            XCTAssertEqual(v.entry.title,title)
            XCTAssertNil(v.entry.deadline)
            XCTAssertNil(v.moment)
            XCTAssertEqual(v.day,now)
        }
        XCTAssertEqual(capture("Review the deadline tomorrow")?.entry.title,"Review the deadline")
        XCTAssertEqual(capture(#"\Title by Friday"#)?.entry.title,"Title by Friday")
        for title in ["Submit due Fri 25:60","Read due Apr 31st","Read due Jan 12nd",
                      "Review due Friday afternoon","Read due in 10000000000000000000 weeks",
                      "Read due Friday due Saturday","Read by Friday due tomorrow",
                      "Call on 31 April at noon","交稿周五下午3点80分截止","Read due Friday 3pm EOD"] {
            XCTAssertTrue(capture(title)!.issue != nil)
            XCTAssertNil(capture(title)!.moment)
        }
    }

    func testDeadlineCapture() throws {
        let d = try Deadline(day:"2027-01-10")
        for title in ["Paper due Jan 10","Paper due January 10, 2027","Paper due 2027-01-10",
                      "Paper 1月10日截止","Paper 截止 2027年1月10日","Paper截止日期：1月10日"] {
            let v = capture(title)!
            XCTAssertNil(v.issue)
            XCTAssertEqual(v.entry.title,"Paper")
            XCTAssertEqual(v.entry.deadline,d)
            XCTAssertNil(v.moment)
            XCTAssertEqual(v.day,now)
        }
        let v = capture("Paper tomorrow due Jan 10")!
        XCTAssertEqual(v.day,"2026-12-20")
        XCTAssertEqual(v.entry.deadline,d)
        XCTAssertEqual(capture("Read due next Friday")?.entry.deadline?.day,"2026-12-25")
        XCTAssertEqual(capture("Check due Feb 29")?.entry.deadline?.day,"2028-02-29")
        XCTAssertEqual(capture("Read due today at 3 pm")?.entry.deadline?.time,"15:00")
        XCTAssertEqual(capture("提交论文 1月10日23:59 AoE截止")?.entry.deadline,
                       try Deadline(day:d.day,time:"23:59",aoe:true))
        XCTAssertNil(capture("Do due diligence")?.entry.deadline)
        XCTAssertEqual(capture(#"\Read due tomorrow"#)?.entry.title,"Read due tomorrow")
        for title in ["Paper due Feb 30", "Paper due Jan 10 25:05 AoE", "Paper due today due tomorrow",
                      "Paper due 2027-02-29", "due Jan 10", "Paper due Jan 10 3pm UK time"] {
            XCTAssertTrue(capture(title)!.issue != nil)
        }
    }

    func testAnywhereOnEarth() throws {
        let ny = TimeZone(identifier:"America/New_York")!
        let sh = TimeZone(identifier:"Asia/Shanghai")!
        let utc = ISO8601DateFormatter()
        let date = utc.date(from:"2026-12-19T17:00:00Z")!
        let v = Capture("Submit paper due Jan 10 23:59 AoE",on:now,today:now,localZone:ny,reference:date)!
        let d = v.entry.deadline!
        XCTAssertNil(v.moment)
        let local = try d.status(at:date,in:ny)
        XCTAssertEqual(local.localDay,"2027-01-11")
        XCTAssertEqual(local.localTime,"06:59")
        XCTAssertEqual(local.days,23)
        XCTAssertEqual(local.tone,.quiet)
        XCTAssertEqual(local.cutoff,utc.date(from:"2027-01-11T11:59:00Z")!)
        XCTAssertEqual(try d.status(at:local.cutoff.addingTimeInterval(-1),in:ny).tone,.near)
        XCTAssertEqual(try d.status(at:local.cutoff,in:ny).tone,.late)
        XCTAssertEqual(try d.status(at:date,in:sh).localTime,"19:59")
        let july = try Deadline(day:"2027-07-10",time:"23:59",aoe:true)
        XCTAssertEqual(try july.status(at:date,in:ny).localTime,"07:59")
        let end = try Deadline(day:d.day,aoe:true).status(at:local.cutoff,in:ny)
        XCTAssertEqual(end.tone,.near)
        XCTAssertEqual(end.cutoff,local.cutoff.addingTimeInterval(60))
        let early = utc.date(from:"2026-12-19T09:00:00Z")!
        XCTAssertEqual(Capture("Write due today AoE",on:now,today:now,localZone:ny,reference:early)?.entry.deadline?.day,old)
    }

    func testAoEClocks() throws {
        let utc = ISO8601DateFormatter()
        let instant = utc.date(from:"2027-01-11T11:59:00Z")!
        for phrase in ["Jan 10 23:59 AoE","Jan 10 23:59 AoE time","Jan 10 at 11:59 p.m. (AoE)",
                       "Jan 10 AoE time at 23:59","Jan 10 23:59 Anywhere on Earth","1月10日23:59 AoE时间"] {
            let timed = ny("Submit " + phrase)
            XCTAssertNil(timed.issue)
            XCTAssertEqual(timed.entry.title,"Submit")
            XCTAssertEqual(timed.moment?.start,instant)
            XCTAssertEqual(timed.day,"2027-01-11")
            XCTAssertEqual(timed.entry.time,"06:59")
            XCTAssertTrue(timed.preview?.contains("23:59 AoE") == true)
            XCTAssertNil(timed.entry.deadline)
            let due = ny("Submit due " + phrase)
            XCTAssertNil(due.issue)
            XCTAssertEqual(due.entry.deadline,try Deadline(day:"2027-01-10",time:"23:59",aoe:true))
            XCTAssertNil(due.moment)
            XCTAssertEqual(due.day,now)
        }
        XCTAssertEqual(ny("提交 1月10日23:59 AoE时间截止").entry.deadline?.aoe,true)
        XCTAssertEqual(ny("提交 1月10日 AoE时间 23:59截止").entry.deadline,
                       try Deadline(day:"2027-01-10",time:"23:59",aoe:true))
        XCTAssertEqual(ny("Submit due AoE time Jan 10 23:59").entry.deadline?.time,"23:59")
        XCTAssertEqual(ny("Call 3pm AoE time").entry.time,"22:00")
        XCTAssertEqual(ny("Call at 23:59 AoE",at:"2026-12-19T09:00:00Z").moment?.start,
                       utc.date(from:"2026-12-19T11:59:00Z"))
        XCTAssertEqual(ny("Call today 23:59 AoE",at:"2026-12-19T12:00:00Z").day,"2026-12-20")
        XCTAssertTrue(ny("Call 3pm AoE ET").issue != nil)
        XCTAssertTrue(ny("Call UTC 3pm AoE").issue != nil)
        XCTAssertEqual(ny("Read about AoE time").entry.title,"Read about AoE time")
        XCTAssertNil(ny(#"\Keep 23:59 AoE"#).moment)
    }

    func testAoETransitions() throws {
        let utc = ISO8601DateFormatter()
        let eastern = TimeZone(identifier:"America/New_York")!
        // The US offset changes during the AoE day, including two local 01:30s in November.
        for (day,clock,localDay,localClock,zulu) in [
            ("2027-03-13","18:59","2027-03-14","01:59","06:59"),
            ("2027-03-13","19:00","2027-03-14","03:00","07:00"),
            ("2027-11-06","17:30","2027-11-07","01:30","05:30"),
            ("2027-11-06","18:30","2027-11-07","01:30","06:30"),
            ("2027-12-31","23:59","2028-01-01","06:59","11:59")
        ] {
            let cutoff = utc.date(from:localDay+"T"+zulu+":00Z")!
            let d = try Deadline(day:day,time:clock,aoe:true)
            let status = try d.status(at:cutoff.addingTimeInterval(-1),in:eastern)
            XCTAssertEqual(status.localDay,localDay)
            XCTAssertEqual(status.localTime,localClock)
            XCTAssertEqual(status.cutoff,cutoff)
            XCTAssertEqual(status.tone,.near)
            XCTAssertEqual(try d.status(at:cutoff,in:eastern).tone,.late)
            XCTAssertEqual(ny("Check " + day + " " + clock + " AoE").moment?.start,cutoff)
        }
        let dayOnly = ny("Submit due Jan 10 (AoE)").entry.deadline!
        let boundary = utc.date(from:"2027-01-11T12:00:00Z")!
        for (id,lastMinute) in [("America/New_York","06:59"),("Europe/London","11:59"),
                                ("Asia/Shanghai","19:59"),("Asia/Kathmandu","17:44")] {
            let zone = TimeZone(identifier:id)!
            let v = try dayOnly.status(at:boundary.addingTimeInterval(-1),in:zone)
            XCTAssertEqual(v.cutoff,boundary)
            XCTAssertEqual(v.localTime,lastMinute)
            XCTAssertEqual(v.days,0)
            XCTAssertEqual(v.tone,.near)
            XCTAssertEqual(try dayOnly.status(at:boundary,in:zone).tone,.late)
        }
    }

    func testDeadlineBoundaries() throws {
        let ny = TimeZone(identifier:"America/New_York")!
        let utc = ISO8601DateFormatter()
        let due = try Deadline(day:"2027-03-14")
        let cutoff = utc.date(from:"2027-03-15T04:00:00Z")!
        XCTAssertEqual(try due.status(at:cutoff.addingTimeInterval(-1),in:ny).label,"Due today")
        XCTAssertEqual(try due.status(at:cutoff,in:ny).label,"Mar 14 · 1 day overdue")
        for n in 1...4 {
            let date = utc.date(from:"2027-03-1\(4-n)T13:00:00Z")!
            let result = try due.status(at:date,in:ny)
            XCTAssertEqual(result.tone,n == 4 ? .quiet : .near)
            XCTAssertEqual(result.days,n)
        }
        for invalid in ["2027-03-14 02:30","2027-11-07 01:30"] {
            XCTAssertTrue(Capture("Read due " + invalid,on:now,today:now,localZone:ny)?.issue != nil)
        }
    }

    func testDeadlineNotebook() throws {
        var row = Entry("Paper",note:"Check Figure 3",subtasks:[Subtask("Run"),Subtask("Upload")])
        row.quadrant = .important
        row.deadline = try Deadline(day:"2027-01-10",time:"23:59",aoe:true)
        row.subtasks[0].deadline = try Deadline(day:now)
        row.subtasks[1].deadline = try Deadline(day:"2027-01-10",aoe:true)
        let db = Notebook(root)
        var plan = try db.load()
        plan.pages[now] = [row]
        plan.move(row.id,to:Day.later)
        try db.save(plan)
        let saved = try Notebook(root).load().pages[Day.later]![0]
        XCTAssertEqual(saved.markdown,row.markdown)
        XCTAssertEqual(saved.deadline,row.deadline)
        XCTAssertEqual(saved.subtasks.map(\.deadline),row.subtasks.map(\.deadline))
        plan.move(row.id,to:now)
        plan.toggleDone(row.id)
        XCTAssertFalse(plan.report(ending:now).contains("due="))
        XCTAssertTrue(plan.report(ending:now).contains("Check Figure 3"))
        XCTAssertThrowsError(try Markdown.decode(row.markdown.replacingOccurrences(of:"23:59",with:"23:60"),day:now))
        XCTAssertThrowsError(try Markdown.decode("- [ ] Test\n    <!-- today: due=2027-01-10 -->",day:now))
    }

    func testPriorityMetadata() throws {
        let original = "- [ ] Write\n  > For Jo\n  - [x] Read"
        XCTAssertEqual(try Markdown.decode(original,day:now).first?.markdown,original)
        let rows = Quadrant.allCases.map { q -> Entry in
            var e = Entry("Write",time:"11:15",note:"For Jo\nNext line",subtasks:[Subtask("Read",done:true)])
            e.quadrant = q
            return e
        }
        let db = Notebook(root)
        var plan = try db.load()
        plan.pages[now] = rows
        plan.toggleNow(rows[0].id,today:now)
        plan.toggleDone(rows[3].id)
        plan.toggleDone(rows[1].id)
        try db.save(plan)
        let saved = try Notebook(root).load()
        XCTAssertEqual(saved.pages[now]?.map(\.markdown),plan.pages[now]?.map(\.markdown))
        XCTAssertEqual(saved.pages[now]?.compactMap(\.quadrant),Quadrant.allCases)
        XCTAssertEqual(saved.pages[now]?.compactMap(\.completionOrder),[2,1])
        XCTAssertTrue(saved.pages[now]![0].isNow)
        XCTAssertFalse(saved.report(ending:now).contains("<!--"))
        XCTAssertTrue(saved.report(ending:now).contains("For Jo"))
    }

    func testEditedPriorities() throws {
        let text = "- [x] Read\n  <!-- today: q=important now -->\n- [ ] Write\n  <!-- today: done=3 -->"
        let rows = try Markdown.decode(text,day:now)
        XCTAssertFalse(rows[0].isNow)
        XCTAssertEqual(rows[0].quadrant,.important)
        XCTAssertNil(rows[1].completionOrder)
        let nowLine = "- [ ] Draft\n  <!-- today: now -->"
        XCTAssertThrowsError(try Markdown.decode(nowLine + "\n" + nowLine,day:now))
        XCTAssertThrowsError(try Markdown.decode(nowLine + "\n  <!-- today: q=urgent -->",day:now))
        for token in ["q=unknown","q=urgent q=neither","now now","done=0","done=-1","other"] {
            XCTAssertThrowsError(try Markdown.decode("- [ ] A\n  <!-- today: \(token) -->",day:now))
        }
        let huge = "- [x] A\n  <!-- today: done=\(Int.max-1) -->\n- [ ] B"
        var plan = Plan([now:try Markdown.decode(huge,day:now)])
        plan.toggleDone(plan.pages[now]![1].id)
        XCTAssertEqual(plan.pages[now]?.compactMap(\.completionOrder),[1,2])
    }

    func testFocusAcrossDates() {
        var a = Entry("A")
        a.quadrant = .urgent
        let b = Entry("B"), c = Entry("C",done:true), later = Entry("D")
        var plan = Plan([old:[a],now:[b,c],Day.later:[later]])
        plan.toggleNow(a.id,today:old)
        plan.carry(before:now,to:now)
        XCTAssertFalse(plan.entry(a.id)!.isNow)
        XCTAssertEqual(plan.entry(a.id)?.quadrant,.urgent)
        plan.toggleNow(b.id,today:now)
        plan.toggleNow(c.id,today:now)
        plan.toggleNow(later.id,today:now)
        XCTAssertTrue(plan.entry(b.id)!.isNow)
        XCTAssertFalse(plan.entry(c.id)!.isNow)
        XCTAssertFalse(plan.entry(later.id)!.isNow)
        plan.toggleNow(a.id,today:now)
        XCTAssertFalse(plan.entry(b.id)!.isNow)
        XCTAssertTrue(plan.entry(a.id)!.isNow)
        plan.move(a.id,to:Day.later)
        XCTAssertFalse(plan.entry(a.id)!.isNow)
        XCTAssertEqual(plan.entry(a.id)?.quadrant,.urgent)
    }

    func testPlainCapture() {
        XCTAssertNil(capture("   "))
        XCTAssertEqual(capture("  Write a draft  ")?.entry.title,"Write a draft")
        XCTAssertNil(capture("Write")?.entry.time)
        XCTAssertEqual(capture("Revisit later")?.day,Day.later)
        XCTAssertEqual(capture("Tomorrow")?.entry.title,"Tomorrow")
        XCTAssertEqual(capture("\\Buy tickets tomorrow")?.entry.title,"Buy tickets tomorrow")
    }

    func testCaptureTimes() {
        XCTAssertEqual(capture("Meeting next Friday 3pm")?.day,"2026-12-25")
        XCTAssertEqual(capture("Meeting next Friday 3pm")?.entry.time,"15:00")
        XCTAssertEqual(capture("读书 明天 9:05")?.day,"2026-12-20")
        XCTAssertEqual(capture("Read 2027-01-01 12am")?.entry.time,"00:00")
        XCTAssertEqual(capture("Read 2027-01-01 12pm")?.day,"2027-01-01")
        XCTAssertEqual(capture("Draft 24:10")?.entry.title,"Draft 24:10")
        XCTAssertNil(Day.date("2026-02-29"))
        XCTAssertEqual(Day.offset("2028-02-28",1),"2028-02-29")
        XCTAssertEqual(Day.offset("2026-12-31",1),"2027-01-01")
    }

    private func ny(_ text: String, at reference: String = "2026-12-19T17:00:00Z") -> Capture {
        Capture(text,on:now,today:now,localZone:TimeZone(identifier:"America/New_York")!,
                reference:ISO8601DateFormatter().date(from:reference)!)!
    }

    func testInvitations() {
        let zoom = "https://us02web.zoom.us/j/00000000000?pwd=abc%2Bdef%3D&from=invite"
        let teams = "https://teams.microsoft.com/l/meetup-join/19%3ameeting_FAKE%40thread.v2/0?context=%7B%22Tid%22%3A%220%22%7D"
        let meet = "https://meet.google.com/abc-defg-hij?authuser=0"
        let result = MeetingText("Chat (\(zoom)) with Jo",note:"Private\n\(teams)\n\(meet)\n\(zoom)")
        XCTAssertEqual(result.title,"Chat with Jo")
        XCTAssertEqual(result.note,"Private")
        XCTAssertEqual(result.links.map(\.provider),["Zoom","Teams","Google Meet"])
        XCTAssertEqual(result.links.map { $0.url.absoluteString },[zoom,teams,meet])
        XCTAssertEqual(MeetingText(zoom).title,"Zoom meeting")
        XCTAssertEqual(MeetingText("会议：\(meet)。").links.first?.url.absoluteString,meet)
        for link in ["https://zoom.us/my/sample", "https://zoom.us/wc/join/123456",
                     "https://teams.live.com/meet/00000?p=123", "https://teams.microsoft.com/meet/00000?p=demo",
                     "https://teams.cloud.microsoft/meet/000", "https://meet.google.com/lookup/example"] {
            XCTAssertEqual(MeetingText("Invite <\(link)>").links.count,1)
        }
        for link in ["http://zoom.us/j/111","zoommtg://zoom.us/j/111","https://zoom.us.example.org/j/1",
                     "https://notzoom.us/j/1","https://zoom.us@evil.example/j/1","https://evil.example@zoom.us/j/1",
                     "https://zoom.us:777/j/1","https://meet.google.com/help",
                     "https://teams.microsoft.com/downloads","https://example.org/?next=\(meet)",
                     "https://zoom.us/j/1/../redirect","https://zoom.us/pricing"] {
            XCTAssertTrue(MeetingText(link).links.isEmpty)
            XCTAssertEqual(MeetingText(link).title,link)
        }
    }

    func testMeetingCapture() throws {
        let zoom = "https://zoom.us/j/00000000000?pwd=abc%2Bdef%3D"
        let meet = "https://meet.google.com/abc-defg-hij"
        for text in ["Review tomorrow at 3 pm UK time \(zoom)", "\(zoom) Review tomorrow 3pm UK time",
                     "Review \(zoom) tomorrow UK time 3pm"] {
            let value = ny(text)
            XCTAssertNil(value.issue)
            XCTAssertEqual(value.entry.meeting.title,"Review")
            XCTAssertEqual(value.entry.meeting.links.first?.url.absoluteString,zoom)
            XCTAssertEqual(value.day,"2026-12-20")
            XCTAssertEqual(value.entry.time,"10:00")
            let reopened = ny(value.datedText!,at:"2026-12-25T17:00:00Z")
            XCTAssertEqual(reopened.moment,value.moment)
            XCTAssertEqual(reopened.entry.meeting.links,value.entry.meeting.links)
        }
        XCTAssertEqual(ny("Review tomorrow 3pm \(zoom)").entry.time,"15:00")
        XCTAssertEqual(ny("Review tomorrow \(meet)").day,"2026-12-20")
        XCTAssertEqual(ny("Review later \(meet)").day,Day.later)
        XCTAssertNil(ny("Review \(meet)").moment)
        XCTAssertEqual(ny("3pm \(zoom)").entry.meeting.title,"Zoom meeting")
        XCTAssertEqual(ny("3pm \(zoom)").entry.time,"15:00")
        XCTAssertEqual(ny("Review 3pm https://example.org/doc").entry.time,"15:00")
        XCTAssertNil(ny("\\Review tomorrow 3pm \(zoom)").moment)
        let item = Entry("Review \(zoom)",time:"15:00",note:"Notes \(meet)",done:true,
                         subtasks:[Subtask("Call at 3pm \(zoom)")])
        let md = Markdown.encode([item],day:now)
        let restored = try Markdown.decode(md,day:now)
        XCTAssertEqual(Markdown.encode(restored,day:now),md)
        XCTAssertEqual(restored[0].meeting.links.count,2)
        XCTAssertTrue(restored[0].subtasks[0].title.contains(zoom))
        let report = Plan([now:restored]).report(ending:now)
        XCTAssertFalse(report.contains("https://"))
        XCTAssertTrue(report.contains("Notes") && report.contains("Call at 3pm"))
    }

    func testZones() {
        for text in ["Call Jo UK time 3pm", "Call Jo at 3 pm UK time", "UK time 15:00 Call Jo",
                     "Call Jo 15:00 Europe/London","Call Jo 英国时间15:00","Call Jo London time 3:00pm"] {
            let v = ny(text)
            XCTAssertEqual(v.entry.title,"Call Jo")
            XCTAssertEqual(v.entry.time,"10:00")
            XCTAssertEqual(v.day,now)
            XCTAssertNil(v.issue)
            XCTAssertTrue(v.preview?.contains("New York") == true)
            XCTAssertEqual(v.moment?.start,ISO8601DateFormatter().date(from:"2026-12-19T15:00:00Z"))
        }
        XCTAssertEqual(ny("视频会议英国时间15:00").entry.title,"视频会议")
        XCTAssertEqual(ny("视频会议英国时间15:00").entry.time,"10:00")
        XCTAssertEqual(ny("Call Jo UK time at 3pm").entry.time,"10:00")
        XCTAssertEqual(ny("Meeting 3pm with Jo").entry.title,"Meeting with Jo")
        XCTAssertTrue(ny("Call Jo UK time 3pm ET").issue != nil)
        XCTAssertEqual(ny("Call Jo 3pm").entry.time,"15:00")
        XCTAssertEqual(ny("Call Jo 3 pm tomorrow").day,"2026-12-20")
        XCTAssertEqual(ny("Call Jo tomorrow UK time 3pm").day,"2026-12-20")
        XCTAssertEqual(ny("Call Jo UK time 3pm tomorrow").day,"2026-12-20")
        XCTAssertEqual(ny("Coffee 8:30am PT").entry.time,"11:30")
        XCTAssertEqual(ny("Coffee 8:30am Asia/Kolkata").entry.time,"22:00")
        XCTAssertEqual(ny("UK time discussion").entry.title,"UK time discussion")
        XCTAssertNil(ny("\\Call Jo UK time 3pm").moment)
        XCTAssertTrue(ny("Call Jo later UK time 3pm").issue != nil)
        XCTAssertTrue(ny("Call Jo 2026-02-30 UK time 3pm").issue != nil)
        XCTAssertTrue(ny("Call Jo 3pm 4pm").issue != nil)
    }

    func testLocalAppointments() {
        let west = TimeZone(identifier:"America/Los_Angeles")!
        func pacific(_ s: String) -> Capture { Capture(s,on:now,today:now,localZone:west)! }
        let text = "12/22下午一点半开会"
        let local = pacific(text)
        XCTAssertNil(local.issue)
        XCTAssertNil(local.preview)
        XCTAssertEqual(local.day,"2026-12-22")
        XCTAssertEqual(local.entry.time,"13:30")
        XCTAssertEqual(local.entry.title,"开会")
        XCTAssertEqual(local.moment?.start,ISO8601DateFormatter().date(from:"2026-12-22T21:30:00Z"))
        for suffix in ["（NewYork Time）"," (new YORK time)","（纽约时间）","(ET)"," (America/New_York)",
                       " New York Time","NewYork Time","纽约时间"] {
            let v = pacific(text + suffix)
            XCTAssertNil(v.issue)
            XCTAssertEqual(v.day,"2026-12-22")
            XCTAssertEqual(v.entry.title,"开会")
            XCTAssertEqual(v.entry.time,"10:30")
            XCTAssertEqual(v.moment?.start,ISO8601DateFormatter().date(from:"2026-12-22T18:30:00Z"))
            XCTAssertEqual(pacific(v.datedText!).moment,v.moment)
            XCTAssertEqual(ny(text + suffix).entry.time,"13:30")
        }
        XCTAssertEqual(pacific("Call 12/22 1:30 pm NewYork Time").entry.time,"10:30")
        XCTAssertEqual(pacific("Call 1:30 pm (NewYork Time)").entry.time,"10:30")
        let compact = pacific("12/22下午1:30ET开会")
        XCTAssertEqual(compact.entry.title,"开会")
        XCTAssertEqual(compact.moment,pacific(text + "（NewYork Time）").moment)
        XCTAssertEqual(pacific(compact.datedText!).moment,compact.moment)
        XCTAssertEqual(pacific("7/22下午一点半开会（NewYork Time）").moment?.start,
                       ISO8601DateFormatter().date(from:"2027-07-22T17:30:00Z"))
        XCTAssertEqual(ny("Call 3pm on 1/2").day,"2027-01-02")
        XCTAssertEqual(ny("Call 2/29 3pm").day,"2028-02-29")
        XCTAssertTrue(ny("Call 2/30 3pm").issue != nil)
        XCTAssertTrue(ny("Call 3pm UK time (ET)").issue != nil)
        XCTAssertEqual(ny("Read 1/2").entry.title,"Read 1/2")
        XCTAssertEqual(ny("Read (NewYork Time)").entry.title,"Read (NewYork Time)")
        XCTAssertEqual(ny("Meet 3pm (Room 2)").entry.title,"Meet (Room 2)")
        XCTAssertEqual(ny("\\" + text).entry.title,text)
        let unknown = pacific(text + "（Atlantis Time）")
        XCTAssertEqual(unknown.moment,local.moment)
        XCTAssertEqual(unknown.entry.title,"开会（Atlantis Time）")
        XCTAssertNil(unknown.issue)
        XCTAssertTrue(unknown.preview?.contains("local time") == true)
        XCTAssertEqual(pacific(unknown.datedText!).moment,local.moment)
        for (input,marker) in [("Call Jo 3pm CST","CST"),("Call Jo Bogus/Zone 3pm","Bogus/Zone"),
                               ("Call Jo 3pm Atlantis time","Atlantis time")] {
            let v = ny(input)
            XCTAssertNil(v.issue)
            XCTAssertTrue(v.entry.title.contains(marker))
            XCTAssertTrue(v.preview?.contains("local time") == true)
            XCTAssertEqual(v.moment,ny("Call Jo 3pm").moment)
        }
    }

    func testRollover() {
        let early = ny("Call Jo UK time 01:30")
        XCTAssertEqual(early.day,old)
        XCTAssertEqual(early.entry.time,"20:30")
        let londonTomorrow = ny("Call Jo tomorrow UK time 14:00",at:"2026-12-20T02:00:00Z")
        XCTAssertEqual(londonTomorrow.day,"2026-12-21")
        let nextYear = ny("Send 2026-12-31 11pm PT")
        XCTAssertEqual(nextYear.day,"2027-01-01")
        XCTAssertEqual(nextYear.entry.time,"02:00")
        let other = Capture("Call Jo UK time 3pm",on:"2027-02-01",today:now,
                            localZone:TimeZone(identifier:"Asia/Shanghai")!)
        XCTAssertEqual(other?.day,"2027-02-01")
        XCTAssertEqual(other?.entry.time,"23:00")
    }

    func testDaylightSaving() {
        // The US and UK change their clocks on different Sundays.
        XCTAssertEqual(ny("Call 2027-03-18 UK time 15:00").entry.time,"11:00")
        XCTAssertEqual(ny("Call 2027-07-01 UK time 15:00").entry.time,"10:00")
        XCTAssertEqual(ny("Call 2027-07-01 UTC 15:00").entry.time,"11:00")
        for text in ["Call 2027-03-28 UK time 01:30", "Call 2027-10-31 UK time 01:30",
                     "Call 2027-03-14 02:30","Call 2027-11-07 01:30"] {
            XCTAssertTrue(ny(text).issue != nil)
            XCTAssertNil(ny(text).moment)
        }
        let first = ny("Call 2027-11-07 05:30 UTC")
        let second = ny("Call 2027-11-07 06:30 UTC")
        XCTAssertEqual(first.entry.time,"01:30")
        XCTAssertEqual(second.entry.time,first.entry.time)
        XCTAssertEqual(second.moment?.start.timeIntervalSince(first.moment!.start),3600)
    }

    func testSubtasks() throws {
        let a = Entry("Paper",time:"10:00",note:"Page 3",subtasks:[Subtask("Draft",done:true),Subtask("校对")])
        let db = Notebook(root)
        var p = try db.load()
        p.pages[old] = [a]
        try db.save(p)
        p.carry(before:now,to:now)
        try db.save(p)
        let saved = try Notebook(root).load()
        let b = saved.pages[now]!.first!
        XCTAssertEqual(b.markdown,"- [ ] @10:00 Paper\n  > Page 3\n  - [x] Draft\n  - [ ] 校对")
        XCTAssertEqual(b.completedSteps,1)
        XCTAssertEqual(saved.search("校对").first?.1.title,"Paper")
        XCTAssertEqual(saved.search("draft").count,1)
        p.move(a.id,to:Day.later)
        p.move(a.id,to:now)
        p.change(a.id) { $0.done = true }
        XCTAssertTrue(p.report(ending:now).contains("  - [x] Draft"))
        XCTAssertThrowsError(try Markdown.decode("  - [ ] Orphan",day:now))
        XCTAssertThrowsError(try Markdown.decode("- [ ] A\n  - [ ] ",day:now))
        XCTAssertThrowsError(try Markdown.decode("- [ ] A\n    - [x] Nested",day:now))
        p.change(a.id) { $0.subtasks.append(Subtask("A\n- [ ] B")) }
        XCTAssertThrowsError(try db.save(p))
        XCTAssertEqual(try Notebook(root).load().pages[now]!.first!.markdown,b.markdown)
    }

    func testRoundTrip() throws {
        let page = [Entry("Read",time:"08:30",note:"page 6\nrevision B"),
                    Entry("@09:18 literal"),Entry("Done",done:true),Entry("休息",parked:true)]
        let text = Markdown.encode(page,day:now)
        let decoded = try Markdown.decode(text,day:now)
        XCTAssertEqual(decoded.map(\.markdown),page.map(\.markdown))
        XCTAssertEqual(decoded[0].note,page[0].note)
        XCTAssertEqual(decoded[1].title,page[1].title)
        XCTAssertTrue(decoded[3].parked)
        XCTAssertThrowsError(try Markdown.decode("# Unknown\npersonal notes",day:now))
    }

    func testMovement() {
        let a = Entry("A",note:"resume here"), b = Entry("B")
        var p = Plan([now:[a,b]])
        p.reorder(a.id,by:1)
        XCTAssertEqual(p.pages[now],[b,a])
        p.move(a.id,to:Day.later)
        XCTAssertEqual(p.pages[Day.later],[a])
        XCTAssertEqual(p.pages[now],[b])
        XCTAssertEqual(p.search("RESUME").first?.1.id,a.id)
    }

    func testReviewAcrossGapsAndDismissal() {
        var p = Plan([old:[Entry("A"),Entry("B",done:true)],"2026-10-01":[Entry("C")],
                      Day.later:[Entry("D")],now:[Entry("E")],"2027-01-01":[Entry("F")]])
        XCTAssertEqual(p.unfinished(before:now).map(\.title),["C","A"])
        var dismissed = p
        dismissed.carry(before:now,to:nil)
        XCTAssertTrue(dismissed.unfinished(before:now).isEmpty)
        XCTAssertTrue(dismissed.pages[old]![0].parked)
        XCTAssertTrue(dismissed.pages[old]![1].done)
        p.carry(before:now,to:now)
        p.carry(before:now,to:now)
        XCTAssertEqual(p.pages[now]?.map(\.title),["E","C","A"])
        XCTAssertEqual(p.pages[old]?.map(\.title),["B"])
        XCTAssertEqual(p.pages[Day.later]?.count,1)
    }

    func testWeeklyWindow() {
        let p = Plan([Day.offset(now,-7):[Entry("Before",done:true)],Day.offset(now,-6):[Entry("First",done:true)],
                      now:[Entry("End",done:true),Entry("Pending")],Day.later:[Entry("Backlog",done:true)]])
        let report = p.report(ending:now)
        XCTAssertTrue(report.contains("First") && report.contains("End"))
        for s in ["Pending","Before","Backlog"] { XCTAssertFalse(report.contains(s)) }
    }

    func testPersistenceAndMove() throws {
        let db = Notebook(root)
        var p = try db.load()
        let task = Entry("蓝莓",time:"12:00",note:"Blue")
        p.pages[old] = [task]
        try db.save(p)
        p.move(task.id,to:now)
        try db.save(p)
        let loaded = try Notebook(root).load()
        XCTAssertEqual(loaded.pages[now]?.first?.markdown,task.markdown)
        XCTAssertTrue(loaded.unfinished(before:now).isEmpty)
        XCTAssertEqual(loaded.search("蓝莓").count,1)
        XCTAssertTrue(try db.load() == p)
    }

    func testExternalEdit() throws {
        let db = Notebook(root)
        var p = try db.load()
        p.pages[now] = [Entry("Initial")]
        try db.save(p)
        let f = root.appendingPathComponent(now+".md")
        let data = "- [ ] Edited in another app"
        try data.write(to:f,atomically:true,encoding:.utf8)
        XCTAssertThrowsError(try db.save(Plan([now:[]])))
        XCTAssertEqual(try String(contentsOf:f,encoding:.utf8),data)
        XCTAssertEqual(try db.load().pages[now]?.first?.title,"Edited in another app")
        try "unexpected content".write(to:f,atomically:true,encoding:.utf8)
        XCTAssertThrowsError(try db.load())
        XCTAssertEqual(try String(contentsOf:f,encoding:.utf8),"unexpected content")
    }

    func testInterruptedMove() throws {
        let db = Notebook(root)
        var p = try db.load()
        p.pages[old] = [Entry("Keep once")]
        try db.save(p)
        let from = root.appendingPathComponent(old+".md")
        let original = try Data(contentsOf:from)
        let empty = Data(Markdown.encode([],day:old).utf8)
        let dest = Data(Markdown.encode(p.pages[old]!,day:now).utf8)
        let patches = [["day":old,"old":original.base64EncodedString(),"new":empty.base64EncodedString()],
                       ["day":now,"new":dest.base64EncodedString()]]
        try JSONEncoder().encode(patches).write(to:root.appendingPathComponent(".pending.json"))
        try empty.write(to:from)
        XCTAssertEqual(try Notebook(root).load().search("Keep once").map(\.0),[now])
        XCTAssertFalse(FileManager.default.fileExists(atPath:root.appendingPathComponent(".pending.json").path))
    }
}
