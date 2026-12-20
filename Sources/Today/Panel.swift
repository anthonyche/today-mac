import AppKit
import ServiceManagement
import SwiftUI
import TodayCore

enum Ink {
    static let orange = Color(red:0.93,green:0.37,blue:0.15)
    static let green = Color(red:0.14,green:0.58,blue:0.44)
    static let faint = Color.primary.opacity(0.085)
    static let muted = Color.secondary
}

// The same little sun appears in the status bar and in the app icon.
struct Sunrise: View {
    var body: some View {
        Canvas { context, size in
            let u = size.width / 40
            let point: (Double,Double) -> CGPoint = { CGPoint(x:$0*u,y:$1*u) }
            var ink = Path()
            for i in 0...8 {
                let a = Double(i) * Double.pi / 8
                ink.move(to:point(20 + cos(a)*13,25 - sin(a)*13))
                ink.addLine(to:point(20 + cos(a)*18,25 - sin(a)*18))
            }
            ink.move(to:point(8,32)); ink.addLine(to:point(32,32))
            context.stroke(ink,with:.color(Ink.orange),style:StrokeStyle(lineWidth:2.7*u,lineCap:.round))
            var disc = Path()
            disc.addArc(center:point(20,25),radius:9.8*u,startAngle:.degrees(180),endAngle:.degrees(360),clockwise:false)
            disc.closeSubpath()
            context.fill(disc,with:.color(Ink.orange))
        }.accessibilityHidden(true)
    }
}

struct Icon: View {
    var name: String
    var text: String
    var action: () -> Void
    @State private var over = false
    init(_ name: String,_ label: String, action: @escaping () -> Void) {
        self.name = name; text = label; self.action = action
    }
    var body: some View {
        Button(action:action) {
            Image(systemName:name).font(.system(size:14,weight:.medium))
                .foregroundStyle(over ? Color.primary : .secondary)
                .frame(width:28,height:28)
                .background(over ? Ink.faint : .clear,in:RoundedRectangle(cornerRadius:7))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).help(text).accessibilityLabel(text).onHover { over = $0 }
    }
}

// A small symbol with a larger, stable hit area for each row action.
struct RowAction: View {
    let symbol: String
    let label: String
    var compact = false
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        let tint = symbol == "trash" ? Color.red : Ink.orange
        return Button(action:action) {
            Image(systemName:symbol).font(.system(size:13,weight:.regular))
                .foregroundColor(hovered ? tint : Color.secondary.opacity(0.8))
                .frame(width:compact ? 21 : 25,height:24)
                .background(hovered ? tint.opacity(0.10) : .clear,in:RoundedRectangle(cornerRadius:6))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hovered = $0 }
            .accessibilityLabel(label).help(label)
    }
}

struct TaskCheck: View {
    let done: Bool
    let title: String
    var parked = false
    var size: CGFloat = 18
    let action: () -> Void
    var body: some View {
        Button(action:action) {
            ZStack {
                Circle().strokeBorder(done ? Ink.green : Color.secondary.opacity(0.58),lineWidth:1.4)
                if done {
                    Circle().fill(Ink.green)
                    Image(systemName:"checkmark").font(.system(size:size*0.56,weight:.bold)).foregroundColor(.white)
                } else if parked { Image(systemName:"minus").foregroundColor(.secondary) }
            }.frame(width:size,height:size).frame(width:18,height:24).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel((done ? "Reopen " : "Complete ") + title)
    }
}

// A drag stays inside this panel. Track row positions in the scroll viewport
// so the empty space below Later works even when its disclosure is closed.
enum ListRegion: Hashable { case later, done, date, quadrant(Quadrant?), row(UUID) }

struct DropZone {
    let day: String
    var before: UUID?
    var quadrant: Quadrant?
}

struct ListFrames: PreferenceKey {
    static var defaultValue: [ListRegion:CGRect] = [:]
    static func reduce(value: inout [ListRegion:CGRect], nextValue: () -> [ListRegion:CGRect]) {
        value.merge(nextValue(),uniquingKeysWith:{ _, new in new })
    }
}

extension View {
    func listRegion(_ region: ListRegion) -> some View {
        background(GeometryReader { geo in
            Color.clear.preference(key:ListFrames.self,value:[region:geo.frame(in:.named("list"))])
        })
    }
}

// Keep the drop targets reachable on a long day. The bottom 44 pt are
// reserved for the pinned Later target, so scrolling never steals a drop.
private struct DragScroller: NSViewRepresentable {
    let direction: CGFloat
    final class Anchor: NSView {
        private var timer: Timer?
        var direction: CGFloat = 0 {
            didSet {
                guard oldValue != direction else { return }
                timer?.invalidate()
                guard direction != 0 else { timer = nil; return }
                let tick = Timer(timeInterval:1.0/50,repeats:true) { [weak self] _ in self?.advance() }
                timer = tick
                RunLoop.main.add(tick,forMode:.common)
            }
        }
        func advance() {
            guard let scroll = enclosingScrollView else { return }
            let clip = scroll.contentView
            let target = clip.constrainBoundsRect(clip.bounds.offsetBy(dx:0,dy:direction*5))
            guard target.origin != clip.bounds.origin else { return }
            clip.scroll(to:target.origin)
            scroll.reflectScrolledClipView(clip)
        }
        deinit { timer?.invalidate() }
    }
    func makeNSView(context: Context) -> Anchor { Anchor() }
    func updateNSView(_ view: Anchor, context: Context) { view.direction = direction }
}

struct RowDrag {
    let id: UUID
    let point: CGPoint
}

private struct JoinButton: View {
    let links: [MeetingLink]
    let join: (MeetingLink) -> Void

    private var label: some View {
        HStack(spacing:3) {
            Text("Join")
            Image(systemName:"arrow.up.right").font(.system(size:10,weight:.semibold))
        }.font(.system(size:12,weight:.medium)).foregroundColor(.accentColor)
            .frame(height:24).fixedSize().contentShape(Rectangle())
    }

    var body: some View {
        if let link = links.first {
            if links.count == 1 {
                Button { join(link) } label: { label }
                    .buttonStyle(.plain).help("Open \(link.provider) · \(link.url.host ?? "")")
                    .accessibilityLabel("Join \(link.provider) meeting")
            } else {
                Menu {
                    ForEach(links.indices,id:\.self) { i in
                        Button("\(i+1) · \(links[i].provider)") { join(links[i]) }
                    }
                } label: { label }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel("Choose a meeting to join")
            }
        }
    }
}

private struct DueLabel: View {
    let status: Deadline.Status?
    var step = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let tone = status?.tone ?? .late
        let amber = scheme == .dark ? Color(red:1,green:0.72,blue:0.37) : Color(red:0.60,green:0.32,blue:0.025)
        let red = scheme == .dark ? Color(red:1,green:0.49,blue:0.46) : Color(red:0.73,green:0.16,blue:0.14)
        let ink: Color = tone == .late ? red : tone == .near ? amber : .secondary
        HStack(spacing:4) {
            Image(systemName:"flag").font(.system(size:11))
            Text((step ? "Step · " : "") + (status?.label ?? "Check deadline"))
                .font(.system(size:12,weight:.medium).monospacedDigit())
                .multilineTextAlignment(.leading).fixedSize(horizontal:false,vertical:true)
        }.foregroundColor(ink).padding(.horizontal,5).padding(.vertical,3)
            .background(ink.opacity(tone == .quiet ? 0 : 0.095),in:RoundedRectangle(cornerRadius:6))
            .help(status?.detail ?? "Check the local time")
    }
}

private struct DuePreview: View {
    let status: Deadline.Status
    var body: some View {
        Label(status.detail,systemImage:"flag")
            .font(.system(size:12,weight:.medium).monospacedDigit())
            .foregroundColor(status.tone == .late ? Color.red : .secondary)
            .fixedSize(horizontal:false,vertical:true)
    }
}

struct Row: View {
    @ObservedObject var model: Model
    let item: Entry
    let day: String
    var active: FocusState<Field?>.Binding
    @State private var hovered = false
    var target = false
    var lifted = false
    var compact = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var current: Bool { item.isNow && day == model.today && item.open }
    private var striking: Bool { item.done && (day == Day.later || model.settling.contains(item.id)) }

    private var selected: Bool { model.selected == item.id && model.focus == nil }
    @ViewBuilder var actions: some View {
        if item.open && day == model.today {
            Button(current ? "Clear Now       ⌘K" : "Set as Now       ⌘K") { model.toggleNow(item.id) }
        }
        if !item.done {
            Menu("Priority") {
                ForEach(Quadrant.allCases,id:\.self) { q in
                    Button { model.prioritize(item.id,q) } label: {
                        if item.quadrant == q { Label(q.label,systemImage:"checkmark") }
                        else { Text(q.label) }
                    }
                }
                Divider()
                Button("Unsorted") { model.prioritize(item.id,nil) }.disabled(item.quadrant == nil)
            }
        }
        if !item.done { Divider() }
        Button(item.deadline == nil ? "Set deadline…" : "Edit deadline…") { model.editDeadline(item) }
        Button("Edit task       ⌘E") { model.edit(item) }
        Button("Add subtask       ⌘↩") { model.beginStep(item.id) }
        if item.time != nil && day != Day.later {
            Button("Add to Calendar…") { model.offerCalendar(item) }
        }
        Button("Leave a note       ⌘R") { model.edit(item,field:.note) }
        Divider()
        if day != model.today { Button("Move to today") { model.move(item.id,to:model.today) } }
        Button("Move to \(day == model.page && day != model.today ? "next day" : "tomorrow")") {
            model.move(item.id,to:Day.offset(day == Day.later ? model.today : day,1))
        }
        if day != Day.later { Button("Move to Later") { model.move(item.id,to:Day.later) } }
        else if model.page != model.today { Button("Move to selected day") { model.move(item.id,to:model.page) } }
        if !item.done && !current { Button("Move to top") { model.move(item.id,to:day,at:0) } }
        Divider()
        Button("Delete",role:.destructive) { model.remove(item.id) }
    }

    private var expanded: Bool { model.expanded.contains(item.id) }

    var body: some View {
        VStack(alignment:.leading,spacing:0) {
            parent.listRegion(.row(item.id)).opacity(lifted ? 0.36 : 1)
            if expanded {
                VStack(alignment:.leading,spacing:2) {
                    ForEach(item.subtasks) { step in
                        if model.stepParent == item.id && model.editingStep == step.id {
                            stepField
                        } else {
                            stepRow(step)
                        }
                    }
                    if model.stepParent == item.id && model.editingStep == nil {
                        stepField
                    } else if model.stepParent != item.id {
                        Button { model.beginStep(item.id) } label: {
                            HStack(spacing:10) {
                                Image(systemName:"plus").frame(width:18)
                                Text("Add subtask")
                            }.font(.system(size:13)).frame(height:25).contentShape(Rectangle())
                        }.buttonStyle(.plain).foregroundColor(.secondary)
                    }
                }.padding(.leading,compact ? 19 : 40).padding(.trailing,compact ? 3 : 11).padding(.bottom,7)
            }
        }
    }

    func stepRow(_ step: Subtask) -> some View {
        let value = model.stepCapture(step.title,on:day,entering:false)
        let when = value?.issue == nil ? value?.moment : nil
        let meeting = MeetingText(when == nil ? step.title : (value?.entry.title ?? step.title))
        let title = meeting.title
        return VStack(alignment:.leading,spacing:0) {
            HStack(alignment:.top,spacing:compact ? 5 : 10) {
                TaskCheck(done:step.done,title:title,size:15) { model.changeStep(item.id,step.id) }
                Text(title).font(.system(size:compact ? 13 : 14)).strikethrough(step.done)
                    .foregroundColor(step.done ? .secondary : .primary)
                    .fixedSize(horizontal:false,vertical:true).frame(minHeight:24)
                    .frame(maxWidth:.infinity,alignment:.leading)
                    .contentShape(Rectangle()).help(title)
                    .onTapGesture(count:2) { model.beginStep(item.id,editing:step) }
                if !compact { stepDetails(step,meeting,when) }
                HStack(spacing:compact ? 0 : 4) {
                    RowAction(symbol:"trash",label:"Delete subtask · " + title,compact:compact) {
                        model.changeStep(item.id,step.id,remove:true)
                    }
                    Menu { stepActions(step,timed:when != nil) } label: {
                        Image(systemName:"ellipsis").foregroundColor(.secondary).frame(width:22,height:24)
                    }.menuStyle(.borderlessButton).menuIndicator(.hidden).tint(Color.secondary.opacity(0.8))
                        .frame(width:24,height:24)
                        .accessibilityLabel("Subtask actions for " + title)
                }
            }
            if !item.done && !step.done, let due = step.deadline {
                deadlineButton(due,step:step).padding(.leading,compact ? 0 : 23)
            }
            if compact && (when != nil || !meeting.links.isEmpty) {
                HStack(spacing:8) { stepDetails(step,meeting,when) }.padding(.leading,22)
            }
        }.padding(.vertical,2).contextMenu { stepActions(step,timed:when != nil) }
    }

    @ViewBuilder func stepDetails(_ step: Subtask, _ meeting: MeetingText, _ when: Moment?) -> some View {
        JoinButton(links:meeting.links,join:model.join)
        if let when {
            Button { model.offerStepCalendar(step,under:item.id) } label: {
                Label(when.day == day ? when.time : (compact ? "\(when.day.dropFirst(5)) · \(when.time)" : "\(when.day) · \(when.time)"),systemImage:"calendar.badge.plus")
                    .font(.system(size:12).monospacedDigit()).foregroundColor(.secondary).frame(height:24)
            }.buttonStyle(.plain).help("Add to Calendar · " + when.label)
                .accessibilityLabel("Add subtask to Calendar · " + when.label)
        }
    }

    @ViewBuilder func stepActions(_ step: Subtask, timed: Bool) -> some View {
        Button(step.deadline == nil ? "Set deadline…" : "Edit deadline…") { model.editDeadline(item,step:step) }
        Button("Edit subtask") { model.beginStep(item.id,editing:step) }
        if timed { Button("Add to Calendar…") { model.offerStepCalendar(step,under:item.id) } }
        Button("Delete subtask",role:.destructive) { model.changeStep(item.id,step.id,remove:true) }
    }

    var stepField: some View {
        let value = model.stepCapture(model.stepText,on:day)
        return VStack(alignment:.leading,spacing:3) {
            HStack(spacing:compact ? 3 : 10) {
                Image(systemName:model.editingStep == nil ? "plus" : "pencil").foregroundColor(Ink.orange).frame(width:18)
                TextField("Add a subtask…",text:$model.stepText).textFieldStyle(.plain)
                    .font(.system(size:14)).focused(active,equals:.subtask(item.id)).onSubmit { model.saveStep() }
                Icon("return","Save subtask") { model.saveStep() }
                Icon("xmark","Close · Esc") { model.cancelStep() }
            }.padding(.vertical,2).background(Ink.orange.opacity(0.06),in:RoundedRectangle(cornerRadius:7))
            if let issue = value?.issue {
                Text(issue).font(.caption).foregroundColor(Ink.orange)
            } else if let moment = value?.moment {
                Label(value?.preview ?? moment.label,systemImage:value?.preview == nil ? "clock" : "globe")
                    .font(.system(size:12,weight:.medium).monospacedDigit()).foregroundColor(.secondary)
                    .fixedSize(horizontal:false,vertical:true).padding(.leading,6)
            } else if value?.entry.time != nil && value?.day == Day.later {
                Text("Include a date to add this to Calendar.").font(.caption).foregroundColor(.secondary)
            }
            if value?.issue == nil, let due = value?.entry.deadline, let status = model.status(due) {
                DuePreview(status:status).padding(.leading,6)
            }
        }
    }

    @ViewBuilder func taskDetails(_ meeting: MeetingText, condensed: Bool = false) -> some View {
        if current {
            Button { model.toggleNow(item.id) } label: {
                Text("Now").font(.system(size:11,weight:.semibold)).foregroundColor(Ink.orange)
                    .padding(.horizontal,6).frame(height:20).background(Ink.orange.opacity(0.11),in:Capsule())
            }.buttonStyle(.plain).help("Clear Now · ⌘K").accessibilityLabel("Clear Now")
        }
        JoinButton(links:meeting.links,join:model.join)
        if !item.subtasks.isEmpty {
            Button { model.showSteps(item.id) } label: {
                HStack(spacing:5) {
                    Text("\(item.completedSteps)/\(item.subtasks.count)").monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.8)
                    if !condensed {
                        Image(systemName:expanded ? "chevron.down" : "chevron.right")
                            .font(.system(size:9,weight:.semibold))
                    }
                }.font(.system(size:12,weight:.medium))
                    .foregroundColor(item.completedSteps == item.subtasks.count ? Ink.green : .secondary)
                    .padding(.horizontal,condensed ? 4 : 7).frame(height:22).background(Ink.faint,in:Capsule())
            }.buttonStyle(.plain).help(expanded ? "Collapse subtasks" : "Show subtasks")
                .accessibilityLabel("\(item.completedSteps) of \(item.subtasks.count) subtasks complete")
        }
        if let clock = item.time {
            Text(clock).font(.system(size:12).monospacedDigit()).foregroundColor(.secondary).frame(height:24)
        }
    }

    private func deadlineButton(_ deadline: Deadline, step: Subtask? = nil) -> some View {
        let status = model.status(deadline)
        return Button { model.editDeadline(item,step:step) } label: {
            DueLabel(status:status)
        }.buttonStyle(.plain).accessibilityLabel("Edit deadline · " + (status?.label ?? "Check time"))
            .accessibilityValue(status?.detail ?? deadline.day)
    }

    private func taskTitle(_ text: String) -> some View {
        Text(text).font(.system(size:compact ? 13.5 : 15,weight:current ? .medium : .regular))
            .strikethrough(striking).foregroundColor(item.open ? .primary : .secondary)
            .lineLimit(3).fixedSize(horizontal:false,vertical:true).frame(minHeight:24)
    }

    var parent: some View {
        let meeting = item.meeting
        return VStack(alignment:.leading,spacing:0) {
            HStack(alignment:.top,spacing:compact ? 5 : 10) {
                TaskCheck(done:item.done,title:meeting.title,parked:item.parked) {
                    model.toggle(item.id,reduceMotion:reduceMotion)
                }
                VStack(alignment:.leading,spacing:4) {
                    if item.open && !compact, let due = item.deadline {
                        ViewThatFits(in:.horizontal) {
                            HStack(spacing:8) {
                                taskTitle(meeting.title).fixedSize()
                                Spacer(minLength:0)
                                deadlineButton(due).fixedSize()
                            }
                            VStack(alignment:.leading,spacing:1) {
                                taskTitle(meeting.title)
                                deadlineButton(due)
                            }
                        }
                    } else { taskTitle(meeting.title) }
                    if !meeting.note.isEmpty && !item.done {
                        HStack(alignment:.firstTextBaseline,spacing:5) {
                            Image(systemName:"arrow.turn.down.right").font(.system(size:11,weight:.semibold)).foregroundColor(Ink.orange)
                            Text(meeting.note).font(.system(size:compact ? 12 : 13)).lineLimit(3)
                                .fixedSize(horizontal:false,vertical:true).foregroundStyle(.secondary)
                        }
                    }
                }.frame(maxWidth:.infinity,alignment:.leading)
                if !compact { taskDetails(meeting) }
                HStack(spacing:compact ? 0 : 4) {
                    RowAction(symbol:"plus",label:"Add subtask · ⌘↩",compact:compact) { model.beginStep(item.id) }
                    RowAction(symbol:"trash",label:"Delete task · " + meeting.title,compact:compact) { model.remove(item.id) }
                    Menu { actions } label: {
                        Image(systemName:"ellipsis").foregroundColor(.secondary).frame(width:22,height:24).contentShape(Rectangle())
                    }.menuStyle(.borderlessButton).menuIndicator(.hidden).tint(Color.secondary.opacity(0.8))
                        .frame(width:compact ? 21 : 24,height:24).help("Task actions").accessibilityLabel("Task actions for " + meeting.title)
                }
            }
            if compact && item.open, let due = item.deadline {
                deadlineButton(due)
            }
            if item.open && !expanded, let step = model.approaching(item.subtasks.filter { !$0.done }.compactMap(\.deadline)) {
                Button { model.showSteps(item.id) } label: { DueLabel(status:step,step:true) }
                    .buttonStyle(.plain).padding(.leading,compact ? 0 : 23)
                    .accessibilityLabel("Show subtasks · " + step.label)
            }
            if compact && (current || !meeting.links.isEmpty || !item.subtasks.isEmpty || item.time != nil) {
                ViewThatFits(in:.horizontal) {
                    HStack(spacing:7) { taskDetails(meeting) }.padding(.leading,23)
                    HStack(spacing:4) { taskDetails(meeting,condensed:true) }
                }
            }
        }
        .padding(.horizontal,compact ? 3 : 11).padding(.vertical,compact ? 4 : (meeting.note.isEmpty || item.done ? 8 : 10))
        .background(selected || target ? Ink.orange.opacity(0.11) : (hovered ? Ink.faint : .clear),in:RoundedRectangle(cornerRadius:10))
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .onTapGesture(count:2) { model.edit(item) }
        .onTapGesture { model.select(item.id) }
        .contextMenu { actions }
        .help(meeting.title + (meeting.note.isEmpty ? "" : "\n" + meeting.note))
    }
}

// The text carries both axes, so priorities are readable without color.
private extension Quadrant {
    func tint(dark: Bool) -> Color {
        switch self {
        case .both: return dark ? Color(red:1,green:0.64,blue:0.55) : Color(red:0.65,green:0.23,blue:0.15)
        case .important: return dark ? Color(red:0.51,green:0.86,blue:0.75) : Color(red:0.07,green:0.43,blue:0.35)
        case .urgent: return dark ? Color(red:1,green:0.79,blue:0.41) : Color(red:0.55,green:0.35,blue:0.045)
        case .neither: return dark ? Color(red:0.67,green:0.76,blue:0.94) : Color(red:0.29,green:0.37,blue:0.53)
        }
    }
}

struct Panel: View {
    @ObservedObject var m: Model
    @FocusState private var active: Field?
    @Environment(\.colorScheme) var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var frames: [ListRegion:CGRect] = [:]
    @GestureState private var dragging: RowDrag?
    @State private var dragSource: UUID?
    #if DEBUG
    var sampleDrag: RowDrag? = nil
    #endif
    var drag: RowDrag? {
        #if DEBUG
        if let sampleDrag { return sampleDrag }
        #endif
        return dragging
    }

    var paper: Color { theme == .dark ? Color(white:0.123) : Color(red:0.998,green:0.993,blue:0.98) }
    var title: String {
        if m.page == m.today { return "Today" }
        if m.page == Day.offset(m.today,1) { return "Tomorrow" }
        if m.page == Day.offset(m.today,-1) { return "Yesterday" }
        return String(Day.label(m.page,year:true).split(separator:",").dropFirst().joined(separator:",")).trimmingCharacters(in:.whitespaces)
    }

    var body: some View {
        GeometryReader { geometry in
            content(narrow:geometry.size.width < 508)
        }
    }

    func content(narrow: Bool) -> some View {
        VStack(spacing:0) {
            if !m.problem.isEmpty {
                VStack(alignment:.leading,spacing:7) {
                    Text(m.problem).font(.callout).lineLimit(3).help(m.problem)
                    HStack {
                        Button("Open folder") { m.openFolder() }
                        Button("Reload") { m.refresh() }
                    }
                }.frame(maxWidth:.infinity,alignment:.leading).padding(12).background(Ink.orange.opacity(0.12))
            }
            switch m.mode {
            case .list: main(narrow:narrow)
            case .editor: editor
            case .deadline: deadlineEditor
            case .find: search
            case .settings: settings
            case .report: report
            }
            Divider().opacity(0.55)
            footer
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
            .disabled(m.calendarBusy)
            .background(paper).foregroundColor(.primary).tint(Ink.orange)
            .clipShape(RoundedRectangle(cornerRadius:20, style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:20,style:.continuous).strokeBorder(Ink.faint,lineWidth:1))
            .overlay(alignment:.bottomTrailing) {
                // A quiet cue for the resizable edges of the borderless window.
                Path { path in
                    for length: CGFloat in [5,9] {
                        path.move(to:CGPoint(x:10-length,y:10))
                        path.addLine(to:CGPoint(x:10,y:10-length))
                    }
                }.stroke(Color.secondary.opacity(0.45),style:StrokeStyle(lineWidth:1.2,lineCap:.round))
                    .frame(width:10,height:10).padding(10)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
            .onChange(of:active) { value in if value != nil || m.mode == .list { m.focus = value } }
            .onChange(of:m.focus) { value in active = value }
            .onAppear { active = m.focus }
    }

    func main(narrow: Bool) -> some View {
        VStack(spacing:0) {
            HStack(spacing:narrow ? 4 : 8) {
                Sunrise().frame(width:narrow ? 27 : 34,height:narrow ? 27 : 34)
                Text(title).font(.system(size:narrow ? 26 : 31,weight:.semibold,design:.serif)).tracking(-0.7).lineLimit(1).minimumScaleFactor(0.75)
                Spacer()
                viewSwitch
                Icon("chevron.left","Previous day") { m.go(Day.offset(m.page,-1)) }
                Icon("chevron.right","Next day") { m.go(Day.offset(m.page,1)) }
                Divider().frame(height:16)
                Icon("magnifyingglass","Search all days · ⌘F") { m.find() }
                Icon("slider.horizontal.3","Preferences · ⌘,") { m.focus = nil; m.mode = .settings }
            }.padding(.horizontal,narrow ? 18 : 24).padding(.top,22).padding(.bottom,16)
            compose
            if let offer = m.offer { calendarCard(offer) }
            ScrollViewReader { proxy in
                GeometryReader { viewport in
                    let size = viewport.size
                    let zone = drag.flatMap { destination($0.point,size) }
                    let overLater = zone?.day == Day.later
                    ScrollView {
                        VStack(alignment:.leading,spacing:0) {
                            if m.page == m.today && !m.pending.isEmpty { triage }
                            HStack {
                                if m.page != m.today {
                                    Button("Today") { m.go(m.today) }.buttonStyle(.plain).foregroundColor(Ink.orange)
                                    Divider().frame(height:12)
                                }
                                Text(Day.label(m.page,year: m.page.prefix(4) != m.today.prefix(4))).font(.system(size:13,weight:.semibold))
                                Spacer()
                                if !m.todayEntries.isEmpty {
                                    let n = m.todayEntries.filter(\.done).count
                                    Text("\(n) of \(m.todayEntries.count)").monospacedDigit()
                                    ProgressView(value: Double(n), total:Double(m.todayEntries.count))
                                        .progressViewStyle(.linear).tint(Ink.green).frame(width:58)
                                        .animation(reduceMotion ? nil : .easeInOut(duration:0.23),value:n)
                                }
                            }.foregroundColor(.secondary).font(.system(size:12))
                                .padding(.horizontal,11).padding(.vertical,12)
                                .background(zone?.day == m.page && zone?.before == nil && zone?.quadrant == nil ? Ink.orange.opacity(0.1) : .clear)
                                .listRegion(.date)
                            dayContent(zone)
                            if !m.doneEntries.isEmpty { doneSection }
                            VStack(alignment:.leading,spacing:0) {
                                Divider().opacity(0.65).padding(.horizontal,10).padding(.top,14)
                                Button { m.showLater.toggle() } label: {
                                    HStack(spacing:8) {
                                        Image(systemName:m.showLater ? "chevron.down" : "chevron.right").font(.system(size:10,weight:.bold)).frame(width:11)
                                        Text("Later").fontWeight(.semibold)
                                        Text("\(m.later.filter(\.open).count)").font(.system(size:12)).monospacedDigit()
                                        Spacer()
                                        if overLater { Text("Drop in Later").font(.caption).foregroundColor(Ink.orange) }
                                        else if !m.showLater, let due = m.laterDeadline { DueLabel(status:due) }
                                        else if m.showLater { Text("Unscheduled").font(.caption) }
                                    }.padding(.horizontal,11).padding(.vertical,13).foregroundColor(.secondary)
                                        .contentShape(Rectangle())
                                }.buttonStyle(.plain)
                                if m.showLater {
                                    if m.later.isEmpty {
                                        Text("Add “later” to the end of a task, or drag one here.").foregroundColor(.secondary).padding(.horizontal,11)
                                    }
                                    ForEach(m.later) { item in row(item,Day.later,zone?.before) }
                                }
                            }
                            .frame(maxWidth:.infinity,alignment:.leading)
                            .padding(.bottom,20)
                            .background(overLater ? Ink.orange.opacity(0.09) : .clear,in:RoundedRectangle(cornerRadius:10))
                            .listRegion(.later)
                        }.padding(.horizontal,17)
                            .background(DragScroller(direction:scrollDirection(size)).allowsHitTesting(false))
                    }
                    .coordinateSpace(name:"list")
                    .onPreferenceChange(ListFrames.self) { frames = $0 }
                    .simultaneousGesture(rowDrag(size))
                    .overlay(alignment:.bottom) {
                        if let drag, let item = m.plan.entry(drag.id) {
                            ZStack(alignment:.bottom) {
                                if pinnedLater(size) {
                                    Text("Drop in Later").font(.system(size:13,weight:.medium))
                                        .frame(maxWidth:.infinity).frame(height:44)
                                        .background(overLater ? Ink.orange.opacity(0.18) : Ink.faint)
                                        .background(paper).clipShape(RoundedRectangle(cornerRadius:10))
                                        .padding(.horizontal,17)
                                }
                                HStack(spacing:8) {
                                    Image(systemName:"line.3.horizontal").foregroundColor(Ink.orange)
                                    Text(item.meeting.title).lineLimit(1)
                                }.font(.system(size:14,weight:.medium)).padding(.horizontal,13).frame(height:35)
                                    .background(paper,in:RoundedRectangle(cornerRadius:10))
                                    .overlay(RoundedRectangle(cornerRadius:10).stroke(Ink.orange.opacity(0.5)))
                                    .shadow(color:.black.opacity(0.12),radius:6,y:3)
                                    .frame(maxWidth:245)
                                    .position(x:min(size.width-126,max(126,drag.point.x)),
                                              y:min(size.height-20,max(20,drag.point.y-24)))
                            }.allowsHitTesting(false)
                        }
                    }
                    .onChange(of:m.scrollTarget) { id in
                        if let id { proxy.scrollTo(id); DispatchQueue.main.async { m.scrollTarget = nil } }
                    }
                }
            }.padding(.top,6)
        }
    }

    var viewSwitch: some View {
        HStack(spacing:1) {
            ForEach([false,true],id:\.self) { matrix in
                let name = matrix ? "Matrix" : "List"
                Button { m.displayMatrix(matrix) } label: {
                    Text(name).font(.system(size:12,weight:.medium))
                        .foregroundColor(m.matrix == matrix ? .primary : .secondary)
                        .padding(.horizontal,10).frame(height:24)
                        .background(m.matrix == matrix ? paper : .clear,in:RoundedRectangle(cornerRadius:6))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).help(name + (matrix ? " · ⌘2" : " · ⌘1"))
                    .accessibilityAddTraits(m.matrix == matrix ? .isSelected : [])
            }
        }.padding(3).background(Ink.faint,in:RoundedRectangle(cornerRadius:8)).fixedSize()
    }

    @ViewBuilder func dayContent(_ zone: DropZone?) -> some View {
        let rows = m.activeEntries
        if m.matrix {
            let loose = rows.filter { $0.quadrant == nil }
            if !loose.isEmpty {
                VStack(alignment:.leading,spacing:0) {
                    HStack {
                        Text("Unsorted").fontWeight(.semibold)
                        Spacer()
                        Text("Drag to a quadrant").font(.caption)
                    }.foregroundColor(.secondary).padding(.horizontal,11).padding(.vertical,4)
                    ForEach(loose) { item in row(item,m.page,zone?.before) }
                }.padding(.bottom,5).listRegion(.quadrant(nil))
            }
            VStack(spacing:9) {
                matrixPair(.both,.important,rows,zone)
                matrixPair(.urgent,.neither,rows,zone)
            }.padding(.horizontal,5)
        } else if m.todayEntries.isEmpty {
            VStack(spacing:7) {
                Text("A little room to think.").font(.system(size:18,design:.serif))
                Text("Add a task above, or pull one up from Later.").foregroundColor(.secondary)
            }.frame(maxWidth:.infinity).padding(.vertical,35)
        } else {
            ForEach(rows) { item in row(item,m.page,zone?.before) }
        }
    }

    func matrixPair(_ left: Quadrant, _ right: Quadrant, _ rows: [Entry], _ zone: DropZone?) -> some View {
        HStack(alignment:.top,spacing:9) {
            quadrant(left,rows,zone)
            quadrant(right,rows,zone)
        }.fixedSize(horizontal:false,vertical:true)
    }

    func quadrant(_ q: Quadrant, _ rows: [Entry], _ zone: DropZone?) -> some View {
        let color = q.tint(dark:theme == .dark)
        let accepting = zone?.day == m.page && zone?.quadrant == q
        let items = rows.filter { $0.quadrant == q }
        let shape = RoundedRectangle(cornerRadius:12,style:.continuous)
        return VStack(alignment:.leading,spacing:1) {
            Text(q.label).font(.system(size:12.5,weight:.semibold)).foregroundColor(color)
                .padding(.leading,4).padding(.bottom,5).lineLimit(1).minimumScaleFactor(0.9)
            ForEach(items) { item in row(item,m.page,zone?.before,compact:true) }
            if items.isEmpty {
                Text(accepting ? "Drop here" : "—").font(.system(size:13))
                    .foregroundColor(accepting ? color : Color.secondary.opacity(0.65))
                    .padding(.leading,5).frame(height:32)
            }
        }.padding(.horizontal,8).padding(.vertical,10)
            .frame(maxWidth:.infinity,minHeight:86,maxHeight:.infinity,alignment:.topLeading)
            .background(color.opacity(accepting ? 0.17 : theme == .dark ? 0.10 : 0.072),in:shape)
            .overlay(shape.strokeBorder(color.opacity(accepting ? 0.7 : 0),lineWidth:1.4))
            .listRegion(.quadrant(q))
    }

    var doneSection: some View {
        VStack(alignment:.leading,spacing:0) {
            Divider().opacity(0.65).padding(.horizontal,10).padding(.top,13)
            Button { m.toggleDoneSection() } label: {
                HStack(spacing:8) {
                    Image(systemName:m.showDone ? "chevron.down" : "chevron.right").font(.system(size:10,weight:.bold)).frame(width:11)
                    Text("Done").fontWeight(.semibold)
                    Text("\(m.doneEntries.count)").font(.system(size:12)).monospacedDigit()
                    Spacer()
                }.foregroundColor(Quadrant.important.tint(dark:theme == .dark))
                    .padding(.horizontal,11).padding(.vertical,11).contentShape(Rectangle())
            }.buttonStyle(.plain)
            if m.showDone {
                ForEach(m.doneEntries) { item in row(item,m.page,nil) }
            }
        }.listRegion(.done)
    }

    func row(_ item: Entry, _ day: String, _ before: UUID?, compact: Bool = false) -> some View {
        Row(model:m,item:item,day:day,active:$active,target:before == item.id && drag?.id != item.id,
            lifted:drag?.id == item.id,compact:compact).id(item.id)
            .transition(reduceMotion ? .identity : .asymmetric(
                insertion:.offset(y:-8).combined(with:.opacity),
                removal:.offset(y:8).combined(with:.opacity)))
    }

    func rowAt(_ point: CGPoint) -> UUID? {
        for (region, rect) in frames where rect.contains(point) {
            if case let .row(id) = region { return id }
        }
        return nil
    }

    func pinnedLater(_ size: CGSize) -> Bool {
        guard let frame = frames[.later] else { return false }
        return frame.minY + 48 > size.height
    }

    func scrollDirection(_ size: CGSize) -> CGFloat {
        guard let point = dragging?.point, CGRect(origin:.zero,size:size).contains(point) else { return 0 }
        if point.y < 26 { return -1 }
        let edge = size.height - (pinnedLater(size) ? 44 : 0)
        return point.y < edge && point.y >= edge-30 ? 1 : 0
    }

    func destination(_ point: CGPoint, _ size: CGSize) -> DropZone? {
        guard CGRect(origin:.zero,size:size).contains(point), let later = frames[.later] else { return nil }
        if pinnedLater(size) && point.y >= size.height - 44 { return DropZone(day:Day.later) }
        if frames[.done]?.contains(point) == true { return nil }
        let day = point.y >= later.minY ? Day.later : m.page
        var result = DropZone(day:day)
        var rows = day == Day.later ? m.later : m.activeEntries
        if m.matrix && day == m.page {
            result.quadrant = Quadrant.allCases.first { frames[.quadrant($0)]?.contains(point) == true }
            // Releasing over a gutter between quadrants must not clear a priority.
            guard result.quadrant != nil || frames[.date]?.contains(point) == true ||
                  frames[.quadrant(nil)]?.contains(point) == true else { return nil }
            rows = rows.filter { $0.quadrant == result.quadrant }
        }
        if let target = rowAt(point), let i = rows.firstIndex(where:{ $0.id == target }),
           let rect = frames[.row(target)] {
            result.before = point.y > rect.midY ? rows.dropFirst(i+1).first?.id : target
        }
        return result
    }

    func rowDrag(_ size: CGSize) -> some Gesture {
        DragGesture(minimumDistance:5,coordinateSpace:.named("list"))
            .updating($dragging) { value, state, _ in
                guard let id = state?.id ?? rowAt(value.startLocation), m.plan.entry(id)?.done == false else { return }
                state = RowDrag(id:id,point:value.location)
            }
            .onChanged { value in
                dragSource = dragging?.id ?? rowAt(value.startLocation)
            }
            .onEnded { value in
                defer { dragSource = nil }
                guard let id = dragSource ?? rowAt(value.startLocation), m.plan.entry(id)?.done == false,
                      let zone = destination(value.location,size) else { return }
                _ = m.drop(id,before:zone.before,on:zone.day,quadrant:zone.quadrant)
            }
    }

    var compose: some View {
        let value = m.capture
        return VStack(alignment:.leading,spacing:5) {
            HStack(spacing:11) {
                Image(systemName:"plus").font(.system(size:15,weight:.medium)).foregroundColor(Ink.orange)
                TextField("Add a task…",text:$m.input)
                    .textFieldStyle(.plain).font(.system(size:15)).focused($active,equals:.add).onSubmit { m.add() }
                if let v = value, v.issue == nil, v.preview == nil, v.day != m.page || v.entry.time != nil {
                    Text([v.day == m.page ? nil : Day.label(v.day),v.entry.time].compactMap{$0}.joined(separator:" · "))
                        .lineLimit(1).font(.caption).foregroundColor(Ink.orange)
                }
                Button { m.add() } label: {
                    Image(systemName:"return").font(.system(size:12,weight:.medium))
                        .frame(width:24,height:21).background(Ink.faint,in:RoundedRectangle(cornerRadius:5))
                }.buttonStyle(.plain).foregroundColor(m.input.isEmpty ? .secondary : Ink.orange).accessibilityLabel("Add task")
            }.padding(.horizontal,13).frame(height:44)
                .background(Color.primary.opacity(0.036),in:RoundedRectangle(cornerRadius:11))
                .overlay(RoundedRectangle(cornerRadius:11).strokeBorder(active == .add ? Ink.orange.opacity(0.5) : Ink.faint))
            if value?.issue == nil, let due = value?.entry.deadline, let status = m.status(due) {
                DuePreview(status:status).padding(.leading,9)
            }
            if let label = value?.preview {
                Label(label,systemImage:"globe").font(.system(size:12,weight:.medium).monospacedDigit())
                    .foregroundColor(.secondary).padding(.leading,9)
            }
            if let issue = value?.issue {
                Text(issue).font(.caption).foregroundColor(Ink.orange).padding(.leading,9)
            }
        }.padding(.horizontal,23)
    }

    func calendarCard(_ offer: CalendarOffer) -> some View {
        VStack(alignment:.leading,spacing:7) {
            HStack(spacing:8) {
                Image(systemName:"calendar.badge.plus").foregroundColor(Ink.orange)
                Text(offer.title).fontWeight(.medium).lineLimit(1).help(offer.title)
                Spacer()
                Text(offer.moment.label).monospacedDigit().foregroundColor(.secondary)
            }
            if offer.moment.start < m.reference() {
                Label("This start time has already passed.",systemImage:"clock").font(.caption).foregroundColor(Ink.orange)
            }
            if let first = offer.links.first {
                HStack {
                    Toggle(offer.links.count == 1 ? "Include \(first.provider) link" : "Include meeting link",
                           isOn:Binding(get:{ offer.includeLink },set:{ m.offer?.includeLink = $0 }))
                        .toggleStyle(.checkbox)
                    if offer.links.count > 1 {
                        Picker("Meeting",selection:Binding(get:{ offer.linkIndex },set:{ m.offer?.linkIndex = $0 })) {
                            ForEach(offer.links.indices,id:\.self) { i in
                                Text("\(i+1) · \(offer.links[i].provider)").tag(i)
                            }
                        }.labelsHidden().fixedSize().disabled(!offer.includeLink)
                    }
                }
            }
            let detail = offer.eventURL == nil ? "Copy the title and time to your default calendar. It may sync."
                : "Copy the title, time and full link to your default calendar. It may sync."
            Text(m.calendarError.isEmpty ? detail : m.calendarError)
                .font(.caption).foregroundColor(m.calendarError.isEmpty ? .secondary : Ink.orange)
                .fixedSize(horizontal:false,vertical:true)
            HStack(spacing:12) {
                Picker("Duration",selection:Binding(get:{ offer.minutes },set:{ m.offer?.minutes = $0 })) {
                    ForEach([15,30,45,60,90,120],id:\.self) { n in Text("\(n) min").tag(n) }
                }.labelsHidden().frame(width:85)
                Spacer()
                Button("Not now") { m.skipCalendar() }.buttonStyle(.plain).foregroundColor(.secondary)
                Button { m.confirmCalendar() } label: {
                    Text(m.calendarBusy ? "Adding…" : "Add to Calendar").fontWeight(.medium)
                        .padding(.horizontal,10).padding(.vertical,5)
                        .background(Ink.orange.opacity(0.15),in:RoundedRectangle(cornerRadius:7))
                }.buttonStyle(.plain)
            }
        }.font(.system(size:13)).padding(12)
            .background(Ink.orange.opacity(0.065),in:RoundedRectangle(cornerRadius:11))
            .padding(.horizontal,23).padding(.top,8)
    }

    var triage: some View {
        HStack(spacing:10) {
            Text("\(m.pending.count) left from earlier").fontWeight(.medium)
            Spacer()
            Button("Today") { m.carry(m.today) }
            Button("Later") { m.carry(Day.later) }
            Button("Dismiss") { m.carry(nil) }.help("Keep on original dates without asking again")
        }.font(.system(size:12)).buttonStyle(.borderless).padding(12)
            .background(Ink.orange.opacity(0.08),in:RoundedRectangle(cornerRadius:10)).padding(.top,6)
    }

    var footer: some View {
        HStack(spacing:13) {
            if !m.notice.isEmpty {
                Text(m.notice).lineLimit(2)
                if m.canUndoRemoval {
                    Button { m.undo() } label: {
                        Text("Undo  ⌘Z").foregroundColor(.primary).padding(.horizontal,8).frame(height:24)
                            .background(Ink.faint,in:RoundedRectangle(cornerRadius:6)).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            } else if m.mode == .list {
                Button { m.mode = .report; m.focus = nil } label: {
                    Label("Last 7 days",systemImage:"clock.arrow.circlepath")
                }.buttonStyle(.plain)
                Spacer()
                if m.selected != nil && m.focus == nil {
                    Text("Space  Done").help("Check or reopen")
                    if let id = m.selected, m.page == m.today, m.todayEntries.contains(where:{ $0.id == id && $0.open }) {
                        Button("⌘K  Now") { m.toggleNow(id) }.buttonStyle(.plain)
                    }
                    Button("⌘R  Note") { if let id = m.selected, let t = m.plan.entry(id) { m.edit(t,field:.note) } }.buttonStyle(.plain)
                    if m.page != m.today { Text("⌘→  Next day") }
                } else { Text("↑ ↓  Select"); Text("⌘N  Add") }
                Text(m.stepParent != nil ? "esc  Close" : m.offer != nil ? "esc  Skip" : "esc  Hide")
            } else {
                Text("esc  Back")
                Spacer()
                Text(m.mode == .editor || m.mode == .deadline ? "⌘↩  Save" : "Today")
            }
        }.font(.system(size:11.5,weight:.medium)).foregroundColor(.secondary)
            .lineLimit(1).minimumScaleFactor(0.85)
            .padding(.horizontal,26).frame(maxWidth:.infinity).frame(height:42)
            .background(Color.primary.opacity(0.018))
    }

    func heading(_ name:String) -> some View {
        HStack(spacing:8) {
            Icon("chevron.left","Back") { m.go(m.page); m.draft = Entry("") }
            Text(name).font(.system(size:25,weight:.semibold,design:.serif))
            Spacer()
        }.padding(.bottom,15)
    }

    var deadlineEditor: some View {
        let original = m.deadlineDraft.original
        let preview = Result { try m.deadlineDraft.value().status(at:m.reference(),in:m.localZone()) }
        return VStack(alignment:.leading,spacing:15) {
            HStack(spacing:8) {
                Icon("chevron.left","Back") { m.closeDeadline() }
                Text("Deadline").font(.system(size:25,weight:.semibold,design:.serif))
                Spacer()
            }
            Text(m.deadlineDraft.title).lineLimit(2).foregroundColor(.secondary)
            Divider()
            HStack {
                DatePicker("Date",selection:$m.deadlineDraft.date,displayedComponents:.date)
                    .datePickerStyle(.field).fixedSize()
                    .environment(\.locale,Locale(identifier:"en_US"))
                    .environment(\.calendar,Day.calendar)
                Spacer()
                Text("Time")
                TextField("End of day",text:$m.deadlineDraft.clock).textFieldStyle(.roundedBorder)
                    .frame(width:95).help("Optional 24-hour time, e.g. 23:59")
            }
            HStack {
                Picker("Time zone",selection:$m.deadlineDraft.aoe) {
                    Text("Local").tag(false)
                    Text("AoE").tag(true)
                }.pickerStyle(.segmented).fixedSize()
                Spacer()
                if m.deadlineDraft.aoe { Text("UTC−12").foregroundColor(.secondary) }
            }
            switch preview {
            case .success(let value):
                VStack(alignment:.leading,spacing:5) {
                    DueLabel(status:value)
                    Text(value.detail).font(.callout).foregroundColor(.secondary)
                        .fixedSize(horizontal:false,vertical:true).textSelection(.enabled)
                }
            case .failure(let error):
                Text(error.localizedDescription).foregroundColor(Ink.orange).fixedSize(horizontal:false,vertical:true)
            }
            Spacer(minLength:0)
            HStack {
                if original != nil {
                    Button("Remove Deadline") { m.saveDeadline(remove:true) }
                }
                Spacer()
                Button("Cancel") { m.closeDeadline() }
                Button("Save") { m.saveDeadline() }.buttonStyle(.borderedProminent)
                    .disabled((try? preview.get()) == nil).keyboardShortcut(.defaultAction)
            }
        }.padding(25)
    }

    var editor: some View {
        VStack(alignment:.leading,spacing:14) {
            heading("Edit task")
            Group {
                Text("Task").foregroundColor(.secondary)
                TextField("Task",text:$m.draft.title).focused($active,equals:.title).textFieldStyle(.roundedBorder).onSubmit { m.saveEdit() }
                Text("Where to pick up").font(.headline)
                Text("Leave yourself a next step. It travels with the task.").foregroundColor(.secondary)
                TextEditor(text:$m.draft.note).font(.body).scrollContentBackground(.hidden)
                    .focused($active,equals:.note).padding(8).background(Ink.faint,in:RoundedRectangle(cornerRadius:10))
                HStack {
                    Text("Time label (optional)")
                    TextField("HH:mm",text:$m.editTime).textFieldStyle(.roundedBorder).frame(width:88)
                        .focused($active,equals:.time).onSubmit { m.saveEdit() }
                    Spacer()
                    Button("Cancel") { m.go(m.page); m.draft = Entry("") }
                    Button("Save") { m.saveEdit() }.buttonStyle(.borderedProminent)
                }
            }
        }.padding(26)
    }

    var search: some View {
        VStack(alignment:.leading,spacing:12) {
            heading("Search all days")
            TextField("Tasks, subtasks, notes or dates",text:$m.query).textFieldStyle(.roundedBorder).focused($active,equals:.find)
            let matches = m.plan.search(m.query)
            ScrollView {
                LazyVStack(alignment:.leading,spacing:12) {
                    if matches.isEmpty { Text("No matches").foregroundColor(.secondary) }
                    ForEach(matches,id:\.1.id) { day,item in
                        Button { m.reveal(item,on:day) } label: {
                            HStack {
                                VStack(alignment:.leading,spacing:3) {
                                    let meeting = item.meeting
                                    Text(meeting.title).strikethrough(item.done)
                                    if !m.query.isEmpty, let step = item.subtasks.first(where:{ $0.title.localizedCaseInsensitiveContains(m.query) }) {
                                        Text("↳ " + MeetingText(step.title).title).lineLimit(1).foregroundColor(.secondary)
                                    }
                                    if !meeting.note.isEmpty { Text(meeting.note).lineLimit(1).foregroundColor(.secondary) }
                                }
                                Spacer()
                                Text(day).font(.callout).foregroundColor(.secondary)
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        Divider()
                    }
                }
            }
        }.padding(26)
    }

    var settings: some View {
        VStack(alignment:.leading,spacing:12) {
            heading("Preferences").padding(.bottom,-8)
            ScrollView {
                VStack(alignment:.leading,spacing:13) {
                    HStack {
                        Text("Global shortcut")
                        Spacer()
                        Picker("Global shortcut",selection:Binding(get:{m.shortcut},set:m.changeShortcut)) {
                            ForEach(Shortcut.allCases,id:\.self) { s in Text(s.rawValue).tag(s) }
                        }.labelsHidden().frame(width:145)
                    }
                    if m.hotkeyError { Text("Shortcut unavailable. Pick another one.").foregroundColor(Ink.orange) }
                    Divider()
                    preference("Keep Open",value:m.keepOpen,update:m.setKeepOpen)
                    Text("Stay visible over other apps. Press \(m.shortcut.rawValue) again to hide.")
                        .font(.callout).foregroundColor(.secondary).padding(.top,-7)
                    HStack {
                        Text("Window size")
                        Spacer()
                        Button("Reset Size  ⌘0") { m.resize?(.reset) }.controlSize(.small)
                    }
                    Text("Drag any edge or corner, or press ⌘+ or ⌘−.")
                        .font(.callout).foregroundColor(.secondary).padding(.top,-7)
                    Divider()
                    preference("Open at Login",value:m.loginStatus == .enabled,update:m.setLogin)
                    if m.loginStatus == .requiresApproval || !m.loginIssue.isEmpty {
                        HStack {
                            Text(m.loginStatus == .requiresApproval ? "Allow Today in System Settings." : m.loginIssue)
                                .fixedSize(horizontal:false,vertical:true).foregroundColor(.secondary)
                            Spacer()
                            Button("Login Items…") { m.openLoginSettings() }
                        }.font(.callout)
                    }
                    preference("Show in Dock",value:m.showInDock,update:m.setDock)
                    Text("The sunrise stays in your menu bar either way.")
                        .font(.callout).foregroundColor(.secondary).padding(.top,-7)
                    Divider()
                    preference("Automatically bring unfinished tasks to today",value:m.autoCarry,update:m.setAuto)
                    Divider()
                    Text("Shortcuts").font(.headline)
                    Text("⌘1   List       ⌘2   Matrix       ⌘K   Set or clear Now\n⌘↩   Add subtask to selected task\n⌘E   Edit       ⌘R   Leave a note       ⌘F   Search\n⌘↑ / ↓   Reorder       ⌘L   Later       ⌘←   Today\n⌘⌫   Delete       ⌘Z   Undo       ← / →   Browse days")
                        .lineSpacing(6).foregroundColor(.secondary)
                    Text("Try “Call Jo tomorrow UK time 3pm” or “买咖啡 明天”. Calendar is optional. Start with \\ to keep the entire title.").fixedSize(horizontal:false,vertical:true)
                }.padding(.vertical,3).padding(.trailing,4)
            }
            Divider()
            HStack {
                Button("Open Markdown folder") { m.openFolder() }
                Button("Reload") { m.refresh() }
                Spacer()
                if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
                    Text("v" + version).font(.caption).foregroundColor(.secondary)
                }
                Button("Quit Today") { NSApp.terminate(nil) }
            }
        }.padding(26).onAppear { m.refreshLogin() }
    }

    func preference(_ name:String, value:Bool, update:@escaping (Bool) -> Void) -> some View {
        Toggle(isOn:Binding(get:{value},set:update)) {
            Text(name).frame(maxWidth:.infinity,alignment:.leading)
        }.toggleStyle(.switch).controlSize(.small)
    }

    var report: some View {
        VStack(alignment:.leading,spacing:12) {
            heading("Last 7 days")
            Text("Completed tasks through " + Day.label(m.page,year:true)).foregroundColor(.secondary)
            ScrollView {
                Text(m.plan.report(ending:m.page)).font(.system(size:13,design:.monospaced)).lineSpacing(5)
                    .textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)
            }
            HStack {
                Button("Save as…") { m.export() }
                Spacer()
                Button("Copy Markdown") { m.copyReport() }.buttonStyle(.borderedProminent)
            }
        }.padding(26)
    }
}
