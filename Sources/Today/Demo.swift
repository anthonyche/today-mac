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
        NSApp.appearance = NSAppearance(named:.aqua)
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
        let size = NSSize(width:Panel.width,height:Panel.height)
        let rect = CGRect(origin:.zero,size:size)
        let host = NSHostingView(rootView:Panel(m:m))
        let window = NSWindow(contentRect:rect,styleMask:.borderless,backing:.buffered,defer:false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.contentView = host
        host.frame = rect
        let target = folder.appendingPathComponent("demo.gif")
        var frames: [(CGImage,Double)] = []

        func snap(_ caption:String,_ seconds:Double,_ code:String = "") {
            RunLoop.main.run(until:Date().addingTimeInterval(0.055))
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
            let dest = NSRect(x:(CGFloat(w)-size.width)/2,y:93,width:size.width,height:size.height)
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
            if [1,4,5,6,9,10,11,14,15,16,17,18,19,20].contains(frames.count) {
                try? bitmap.representation(using:.png,properties:[:])?.write(to:folder.appendingPathComponent("preview-\(frames.count).png"))
            }
        }

        snap("Your day in one shortcut.",1.35,"⌥ Space")
        m.input = "Send the draft"
        snap("A title is enough.",1.05)
        m.add()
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
        for (x,y) in [(160,168),(186,211),(207,257),(230,301)] {
            host.rootView = Panel(m:m,sampleDrag:RowDrag(id:groceries.id,point:CGPoint(x:x,y:y)))
            snap("Drag a task into Later.",y == 301 ? 1.0 : 0.18)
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
