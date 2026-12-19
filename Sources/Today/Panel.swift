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
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        let tint = symbol == "trash" ? Color.red : Ink.orange
        return Button(action:action) {
            Image(systemName:symbol).font(.system(size:13,weight:.regular))
                .foregroundColor(hovered ? tint : Color.secondary.opacity(0.8))
                .frame(width:25,height:24)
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
enum ListRegion: Hashable { case later, row(UUID) }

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

struct Row: View {
    @ObservedObject var model: Model
    let item: Entry
    let day: String
    var active: FocusState<Field?>.Binding
    @State private var hovered = false
    var target = false
    var lifted = false
    private var selected: Bool { model.selected == item.id && model.focus == nil }
    @ViewBuilder var actions: some View {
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
        Button("Move to top") { model.move(item.id,to:day,at:0) }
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
                }.padding(.leading,40).padding(.trailing,11).padding(.bottom,7)
            }
        }
    }

    func stepRow(_ step: Subtask) -> some View {
        let value = model.stepCapture(step.title,on:day)
        let when = value?.issue == nil ? value?.moment : nil
        let meeting = MeetingText(when == nil ? step.title : (value?.entry.title ?? step.title))
        let title = meeting.title
        return HStack(alignment:.top,spacing:10) {
            TaskCheck(done:step.done,title:title,size:15) { model.changeStep(item.id,step.id) }
            Text(title).font(.system(size:14)).strikethrough(step.done)
                .foregroundColor(step.done ? .secondary : .primary)
                .fixedSize(horizontal:false,vertical:true).frame(minHeight:24)
                .frame(maxWidth:.infinity,alignment:.leading)
                .contentShape(Rectangle()).help(title)
                .onTapGesture(count:2) { model.beginStep(item.id,editing:step) }
            JoinButton(links:meeting.links,join:model.join)
            if let when {
                Button { model.offerStepCalendar(step,under:item.id) } label: {
                    Label(when.day == day ? when.time : "\(when.day) · \(when.time)",systemImage:"calendar.badge.plus")
                        .font(.system(size:12).monospacedDigit()).foregroundColor(.secondary).frame(height:24)
                }.buttonStyle(.plain).help("Add to Calendar · " + when.label)
                    .accessibilityLabel("Add subtask to Calendar · " + when.label)
            }
            HStack(spacing:4) {
                RowAction(symbol:"trash",label:"Delete subtask · " + title) {
                    model.changeStep(item.id,step.id,remove:true)
                }
                Menu { stepActions(step,timed:when != nil) } label: {
                    Image(systemName:"ellipsis").foregroundColor(.secondary).frame(width:22,height:24)
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).tint(Color.secondary.opacity(0.8))
                    .frame(width:24,height:24)
                    .accessibilityLabel("Subtask actions for " + title)
            }
        }.padding(.vertical,2).contextMenu { stepActions(step,timed:when != nil) }
    }

    @ViewBuilder func stepActions(_ step: Subtask, timed: Bool) -> some View {
        Button("Edit subtask") { model.beginStep(item.id,editing:step) }
        if timed { Button("Add to Calendar…") { model.offerStepCalendar(step,under:item.id) } }
        Button("Delete subtask",role:.destructive) { model.changeStep(item.id,step.id,remove:true) }
    }

    var stepField: some View {
        let value = model.stepCapture(model.stepText,on:day)
        return VStack(alignment:.leading,spacing:3) {
            HStack(spacing:10) {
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
        }
    }

    var parent: some View {
        let meeting = item.meeting
        return HStack(alignment:.top,spacing:11) {
            TaskCheck(done:item.done,title:meeting.title,parked:item.parked) { model.toggle(item.id) }
            VStack(alignment:.leading,spacing:4) {
                Text(meeting.title).font(.system(size:15,weight:.regular))
                    .strikethrough(item.done).foregroundColor(item.open ? .primary : .secondary)
                    .lineLimit(3).fixedSize(horizontal:false,vertical:true).frame(minHeight:24)
                if !meeting.note.isEmpty && !item.done {
                    HStack(alignment:.firstTextBaseline,spacing:5) {
                        Image(systemName:"arrow.turn.down.right").font(.system(size:11,weight:.semibold)).foregroundColor(Ink.orange)
                        Text(meeting.note).font(.system(size:13)).lineLimit(3)
                            .fixedSize(horizontal:false,vertical:true).foregroundStyle(.secondary)
                    }
                }
            }.frame(maxWidth:.infinity,alignment:.leading)
            JoinButton(links:meeting.links,join:model.join)
            if !item.subtasks.isEmpty {
                Button { model.showSteps(item.id) } label: {
                    HStack(spacing:5) {
                        Text("\(item.completedSteps)/\(item.subtasks.count)").monospacedDigit()
                        Image(systemName:expanded ? "chevron.down" : "chevron.right")
                            .font(.system(size:9,weight:.semibold))
                    }.font(.system(size:12,weight:.medium))
                        .foregroundColor(item.completedSteps == item.subtasks.count ? Ink.green : .secondary)
                        .padding(.horizontal,7).frame(height:22).background(Ink.faint,in:Capsule())
                }.buttonStyle(.plain).help(expanded ? "Collapse subtasks" : "Show subtasks")
                    .accessibilityLabel("\(item.completedSteps) of \(item.subtasks.count) subtasks complete")
            }
            if let clock = item.time {
                Text(clock).font(.system(size:12).monospacedDigit()).foregroundColor(.secondary).frame(height:24)
            }
            HStack(spacing:4) {
                RowAction(symbol:"plus",label:"Add subtask · ⌘↩") { model.beginStep(item.id) }
                RowAction(symbol:"trash",label:"Delete task · " + meeting.title) { model.remove(item.id) }
                Menu { actions } label: {
                    Image(systemName:"ellipsis").foregroundColor(.secondary).frame(width:22,height:24).contentShape(Rectangle())
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).tint(Color.secondary.opacity(0.8))
                    .frame(width:24,height:24).help("Task actions")
            }
        }
        .padding(.horizontal,11).padding(.vertical,meeting.note.isEmpty || item.done ? 8 : 10)
        .background(selected || target ? Ink.orange.opacity(0.11) : (hovered ? Ink.faint : .clear),in:RoundedRectangle(cornerRadius:10))
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .onTapGesture(count:2) { model.edit(item) }
        .onTapGesture { model.select(item.id) }
        .contextMenu { actions }
        .help(meeting.title + (meeting.note.isEmpty ? "" : "\n" + meeting.note))
    }
}

struct Panel: View {
    @ObservedObject var m: Model
    @FocusState private var active: Field?
    @Environment(\.colorScheme) var theme
    @State private var frames: [ListRegion:CGRect] = [:]
    @GestureState private var dragging: RowDrag?
    #if DEBUG
    var sampleDrag: RowDrag? = nil
    #endif
    var drag: RowDrag? {
        #if DEBUG
        if let sampleDrag { return sampleDrag }
        #endif
        return dragging
    }
    static let width: CGFloat = 528
    static let height: CGFloat = 564

    var paper: Color { theme == .dark ? Color(white:0.123) : Color(red:0.998,green:0.993,blue:0.98) }
    var title: String {
        if m.page == m.today { return "Today" }
        if m.page == Day.offset(m.today,1) { return "Tomorrow" }
        if m.page == Day.offset(m.today,-1) { return "Yesterday" }
        return String(Day.label(m.page,year:true).split(separator:",").dropFirst().joined(separator:",")).trimmingCharacters(in:.whitespaces)
    }

    var body: some View {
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
            case .list: main
            case .editor: editor
            case .find: search
            case .settings: settings
            case .report: report
            }
            Divider().opacity(0.55)
            footer
        }.frame(width:Self.width,height:Self.height)
            .disabled(m.calendarBusy)
            .background(paper).foregroundColor(.primary).tint(Ink.orange)
            .clipShape(RoundedRectangle(cornerRadius:20, style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:20,style:.continuous).strokeBorder(Ink.faint,lineWidth:1))
            .onChange(of:active) { value in if value != nil || m.mode == .list { m.focus = value } }
            .onChange(of:m.focus) { value in active = value }
            .onAppear { active = m.focus }
    }

    var main: some View {
        VStack(spacing:0) {
            HStack(spacing:8) {
                Sunrise().frame(width:34,height:34)
                Text(title).font(.system(size:31,weight:.semibold,design:.serif)).tracking(-0.7).lineLimit(1).minimumScaleFactor(0.75)
                Spacer()
                if m.page != m.today { Button("Today") { m.go(m.today) }.buttonStyle(.plain).foregroundColor(Ink.orange) }
                Icon("chevron.left","Previous day") { m.go(Day.offset(m.page,-1)) }
                Icon("chevron.right","Next day") { m.go(Day.offset(m.page,1)) }
                Divider().frame(height:16)
                Icon("magnifyingglass","Search all days · ⌘F") { m.find() }
                Icon("slider.horizontal.3","Preferences · ⌘,") { m.focus = nil; m.mode = .settings }
            }.padding(.horizontal,24).padding(.top,22).padding(.bottom,16)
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
                                Text(Day.label(m.page,year: m.page.prefix(4) != m.today.prefix(4))).font(.system(size:13,weight:.semibold))
                                Spacer()
                                if !m.todayEntries.isEmpty {
                                    let n = m.todayEntries.filter(\.done).count
                                    Text("\(n) of \(m.todayEntries.count)").monospacedDigit()
                                    ProgressView(value: Double(n), total:Double(m.todayEntries.count))
                                        .progressViewStyle(.linear).tint(Ink.green).frame(width:58)
                                }
                            }.foregroundColor(.secondary).font(.system(size:12))
                                .padding(.horizontal,11).padding(.vertical,12)
                                .background(zone?.day == m.page && zone?.before == nil ? Ink.orange.opacity(0.1) : .clear)
                            if m.todayEntries.isEmpty {
                                VStack(spacing:7) {
                                    Text("A little room to think.").font(.system(size:18,design:.serif))
                                    Text("Add a task above, or pull one up from Later.").foregroundColor(.secondary)
                                }.frame(maxWidth:.infinity).padding(.vertical,35)
                            }
                            ForEach(m.todayEntries) { item in row(item,m.page,zone?.before) }
                            VStack(alignment:.leading,spacing:0) {
                                Divider().opacity(0.65).padding(.horizontal,10).padding(.top,14)
                                Button { m.showLater.toggle() } label: {
                                    HStack(spacing:8) {
                                        Image(systemName:m.showLater ? "chevron.down" : "chevron.right").font(.system(size:10,weight:.bold)).frame(width:11)
                                        Text("Later").fontWeight(.semibold)
                                        Text("\(m.later.filter(\.open).count)").font(.system(size:12)).monospacedDigit()
                                        Spacer()
                                        if overLater { Text("Drop in Later").font(.caption).foregroundColor(Ink.orange) }
                                        else if m.showLater { Text("No date").font(.caption) }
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

    func row(_ item: Entry, _ day: String, _ before: UUID?) -> some View {
        Row(model:m,item:item,day:day,active:$active,target:before == item.id && drag?.id != item.id,
            lifted:drag?.id == item.id).id(item.id)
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

    func destination(_ point: CGPoint, _ size: CGSize) -> (day:String,before:UUID?)? {
        guard CGRect(origin:.zero,size:size).contains(point), let later = frames[.later] else { return nil }
        if pinnedLater(size) && point.y >= size.height - 44 { return (Day.later,nil) }
        let day = point.y >= later.minY ? Day.later : m.page
        if let target = rowAt(point), m.plan.day(of:target) == day,
           let rect = frames[.row(target)], point.y > rect.midY,
           let rows = m.plan.pages[day], let i = rows.firstIndex(where:{ $0.id == target }) {
            return (day,rows.dropFirst(i+1).first?.id)
        }
        return (day,rowAt(point))
    }

    func rowDrag(_ size: CGSize) -> some Gesture {
        DragGesture(minimumDistance:5,coordinateSpace:.named("list"))
            .updating($dragging) { value, state, _ in
                guard let id = state?.id ?? rowAt(value.startLocation) else { return }
                state = RowDrag(id:id,point:value.location)
            }
            .onEnded { value in
                guard let id = rowAt(value.startLocation), let zone = destination(value.location,size) else { return }
                _ = m.drop(id,before:zone.before,on:zone.day)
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
                    Button("⌘R  Note") { if let id = m.selected, let t = m.plan.entry(id) { m.edit(t,field:.note) } }.buttonStyle(.plain)
                    Text("⌘→  Next day")
                } else { Text("↑ ↓  Select"); Text("⌘N  Add") }
                Text(m.stepParent != nil ? "esc  Close" : m.offer != nil ? "esc  Skip" : "esc  Hide")
            } else {
                Text("esc  Back")
                Spacer()
                Text(m.mode == .editor ? "⌘↩  Save" : "Today")
            }
        }.font(.system(size:11.5,weight:.medium)).foregroundColor(.secondary)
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
                    Text("⌘↩   Add subtask to selected task\n⌘E   Edit       ⌘R   Leave a note       ⌘F   Search\n⌘↑ / ↓   Reorder       ⌘L   Later       ⌘←   Today\n⌘⌫   Delete       ⌘Z   Undo       ← / →   Browse days")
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
