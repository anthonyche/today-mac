#if DEBUG
import SwiftUI
import AppKit
import TodayCore
import ImageIO
import UniformTypeIdentifiers

// Render the success path without asking for macOS access or writing events.
private final class DemoCalendar: CalendarWriter {
    var added: CalendarOffer?
    func authorize(_ completion: @escaping (Result<Void,Error>) -> Void) { completion(.success(())) }
    func save(_ offer: CalendarOffer) throws { added = offer }
}

// Exercise the real panel and model with a dated, in-memory notebook.
// No capture of the user's desktop, preferences or files.
@MainActor
enum Demo {
    static func render(into folder: URL) throws {
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        let dark = ProcessInfo.processInfo.environment["TODAY_DEMO_DARK"] == "1"
        NSApp.appearance = NSAppearance(named:dark ? .darkAqua : .aqua)
        let calendar = DemoCalendar()
        let m = Model(book:nil,now:"2026-05-11",calendar:calendar)
        m.shortcut = .optionSpace
        m.localZone = { TimeZone(identifier:"America/New_York")! }
        m.reference = { ISO8601DateFormatter().date(from:"2026-05-11T12:00:00Z")! }
        let article = Entry("Finish the field notes")
        let ticket = Entry("Book train tickets")
        let copy = Entry("Meet the editor https://meet.google.com/abc-defg-hij",time:"14:30")
        let groceries = Entry("Pick up lemons")
        m.plan = Plan([m.today:[article,ticket,copy,groceries],Day.later:[Entry("Try the new bike route"),Entry("Replant basil")],
                       "2026-05-07":[Entry("Choose cover photos",done:true), Entry("Plan the north trail walk",done:true)],
                       "2026-05-09":[Entry("Scan the negatives",done:true)]])
        m.plan.change(article.id) { $0.quadrant = .important }
        m.plan.change(ticket.id) { $0.quadrant = .urgent }
        m.plan.change(copy.id) { $0.quadrant = .both }
        m.plan.change(groceries.id) { $0.quadrant = .neither }
        let rect = CGRect(origin:.zero,size:PanelLayout.standard)
        let host = NSHostingView(rootView:Panel(m:m))
        let window = NSWindow(contentRect:rect,styleMask:.borderless,backing:.buffered,defer:false)
        window.isOpaque = false
        window.backgroundColor = .clear
        host.sizingOptions = []
        window.contentView = host
        host.frame = rect
        let target = folder.appendingPathComponent("demo.gif")
        var frames: [(CGImage,Double)] = []

        func snap(_ caption:String,_ seconds:Double,_ code:String = "") {
            RunLoop.main.run(until:Date().addingTimeInterval(0.055))
            let rect = host.bounds
            let size = rect.size
            host.layoutSubtreeIfNeeded()
            host.displayIfNeeded()
            guard let rep = host.bitmapImageRepForCachingDisplay(in:rect) else { fatalError("Missing bitmap") }
            host.cacheDisplay(in:rect,to:rep)
            guard let panel = rep.cgImage else { fatalError("Missing panel") }
            let image = NSImage(cgImage:panel,size:size)
            let w = 730, h = 710
            let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w,pixelsHigh:h,bitsPerSample:8,
                                          samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,
                                          bytesPerRow:0,bitsPerPixel:0)!
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:bitmap)
            let bg = NSRect(x:0,y:0,width:w,height:h)
            NSGradient(starting:NSColor(red:0.956,green:0.936,blue:0.896,alpha:1),
                       ending:NSColor(red:0.9,green:0.86,blue:0.804,alpha:1))!.draw(in:bg,angle:-65)
            NSGraphicsContext.saveGraphicsState()
            let shade = NSShadow()
            shade.shadowColor = NSColor.black.withAlphaComponent(0.18)
            shade.shadowBlurRadius = 26
            shade.shadowOffset = NSSize(width:0,height:-10)
            shade.set()
            let dest = NSRect(x:(CGFloat(w)-size.width)/2,y:93+(PanelLayout.standard.height-size.height)/2,width:size.width,height:size.height)
            NSColor.white.setFill()
            NSBezierPath(roundedRect:dest,xRadius:20,yRadius:20).fill()
            NSGraphicsContext.restoreGraphicsState()
            image.draw(in:dest)
            let label = NSAttributedString(string:caption,attributes:[.font:NSFont.systemFont(ofSize:16,weight:.medium),
                    .foregroundColor:NSColor(red:0.27,green:0.23,blue:0.21,alpha:1)])
            let key = NSAttributedString(string:code,attributes:[.font:NSFont.monospacedSystemFont(ofSize:14,weight:.medium),
                    .foregroundColor:NSColor(red:0.42,green:0.24,blue:0.15,alpha:1)])
            let extra = code.isEmpty ? 0 : key.size().width + 34
            let start = (CGFloat(w) - label.size().width - extra)/2
            if !code.isEmpty {
                NSColor.white.withAlphaComponent(0.62).setFill()
                NSBezierPath(roundedRect:NSRect(x:start,y:29,width:key.size().width+20,height:30),xRadius:7,yRadius:7).fill()
                key.draw(at:NSPoint(x:start+10,y:35))
            }
            label.draw(at:NSPoint(x:start+extra,y:34))
            NSGraphicsContext.restoreGraphicsState()
            frames.append((bitmap.cgImage!,seconds))
            if frames.count <= 40 {
                try? bitmap.representation(using:.png,properties:[:])?.write(to:folder.appendingPathComponent("preview-\(frames.count).png"))
            }
        }

        snap("Your day in one shortcut.",1.35,"⌥ Space")
        m.input = "Send the draft"
        snap("A title is enough.",1.05)
        m.add()
        let draft = m.todayEntries.last!
        m.displayMatrix(true)
        snap("Sort by importance and urgency when it helps.",2.0,"⌘ 2")
        for (x,y) in [(120,100),(131,130),(152,158)] {
            host.rootView = Panel(m:m,sampleDrag:RowDrag(id:draft.id,point:CGPoint(x:x,y:y)))
            snap("Drag into any quadrant.",y == 158 ? 0.78 : 0.14)
        }
        host.rootView = Panel(m:m)
        precondition(m.drop(draft.id,before:nil,on:m.page,quadrant:.both))
        m.toggleNow(draft.id)
        m.selected = nil
        snap("Pick one task for Now.",2.0,"⌘ K")
        window.setContentSize(CGSize(width:rect.width+64,height:rect.height+48))
        snap("Make room without moving the center.",1.6,"⌘ +")
        window.setContentSize(rect.size)
        snap("Back to the original size.",1.0,"⌘ 0")
        m.displayMatrix(false)
        snap("Now stays at the top of your list.",1.35,"⌘ 1")
        m.toggle(draft.id)
        snap("Check it off.",0.55)
        m.finishCompletion(draft.id)
        m.selected = nil
        snap("Done keeps today's progress in sight.",1.8)
        m.toggleDoneSection()
        m.beginStep(article.id)
        m.stepText = "Choose three photos"
        snap("Break a task into steps.",1.25,"⌘ Return")
        m.saveStep()
        m.stepText = "Check the trail names"
        m.saveStep()
        m.cancelStep()
        m.selected = nil
        snap("Press Return for the next one.",1.15)
        m.changeStep(article.id,m.plan.entry(article.id)!.subtasks[0].id)
        snap("Check off one step at a time.",1.35)
        m.showSteps(article.id)
        snap("Fold the details away.",1.25)
        for (x,y) in [(160,168),(186,211),(207,257),(230,291)] {
            host.rootView = Panel(m:m,sampleDrag:RowDrag(id:groceries.id,point:CGPoint(x:x,y:y)))
            snap("Drag a task into Later.",y == 291 ? 1.0 : 0.18)
        }
        host.rootView = Panel(m:m)
        precondition(m.drop(groceries.id,before:nil,on:Day.later))
        snap("It can wait.",1.45)
        m.showLater = false
        m.notice = ""
        m.beginStep(article.id)
        m.stepText = "Call Jo"
        snap("A subtask can have a time, too.",1.1)
        m.stepText = "Call Jo 3pm"
        snap("Add a time zone if you need one.",0.85)
        m.stepText = "Call Jo 3pm UK time"
        snap("See the time on your Mac before you save.",2.15)
        let link = "https://zoom.us/j/000000000"
        m.stepText += " " + link
        snap("Paste a meeting link on the same line.",1.85)
        m.saveStep()
        precondition(m.offer?.links.count == 1 && m.offer?.eventURL == nil)
        snap("The link stays on your Mac by default.",2.25)
        m.offer?.includeLink = true
        snap("Include the link in this event if you like.",2.15)
        m.confirmCalendar()
        precondition(calendar.added?.step != nil && calendar.added?.title == "Call Jo" && calendar.added?.moment.time == "10:00")
        precondition(calendar.added?.eventURL?.absoluteString == link)
        m.selected = nil
        snap("Join from a task or a subtask.",2.15)
        m.notice = ""
        m.edit(m.plan.entry(article.id)!,field:.note)
        m.draft.note = "Start with the photos from the north trail."
        snap("Leave yourself a note.",1.25,"⌘ R")
        m.saveEdit()
        m.move(article.id,to:Day.offset(m.today,1))
        m.go(Day.offset(m.today,1))
        m.notice = ""
        snap("Tomorrow, pick up where you left off.",2)
        guard let dest = CGImageDestinationCreateWithURL(target as CFURL,UTType.gif.identifier as CFString,frames.count,nil) else { fatalError() }
        CGImageDestinationSetProperties(dest,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFLoopCount:0]] as CFDictionary)
        for frame in frames {
            CGImageDestinationAddImage(dest,frame.0,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFDelayTime:frame.1]] as CFDictionary)
        }
        guard CGImageDestinationFinalize(dest) else { fatalError("Could not encode demo") }
        print("Rendered \(frames.count) frames in \(folder.path)")
    }
}
#endif
