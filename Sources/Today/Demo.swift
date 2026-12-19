#if DEBUG
import SwiftUI
import AppKit
import TodayCore
import ImageIO
import UniformTypeIdentifiers

// Exercise the real panel and model with a dated, in-memory notebook.
// No capture of the user's desktop, preferences or files.
@MainActor
enum Demo {
    static func render(into folder: URL) throws {
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        NSApp.appearance = NSAppearance(named:.aqua)
        let m = Model(book:nil,now:"2026-05-11")
        m.shortcut = .optionSpace
        m.localZone = { TimeZone(identifier:"America/New_York")! }
        m.reference = { ISO8601DateFormatter().date(from:"2026-05-11T12:00:00Z")! }
        let article = Entry("Finish the field notes")
        let ticket = Entry("Book train tickets")
        let copy = Entry("Review the print proof",time:"14:30")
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
            if [1,10,13,14,15,16,17,18,19].contains(frames.count) {
                try? bitmap.representation(using:.png,properties:[:])?.write(to:folder.appendingPathComponent("preview-\(frames.count).png"))
            }
        }

        snap("Your day in one shortcut.",1.8,"⌥ Space")
        for part in ["Sen","Send the","Send the draft"] {
            m.input = part
            snap("A title is enough.",part.hasSuffix("draft") ? 0.85 : 0.18)
        }
        m.add(); m.focus = nil
        snap("A title is enough.",1.1,"Return")
        m.select(ticket.id)
        snap("Move a task up.",0.65,"⌘ ↑")
        m.commit { $0.reorder(ticket.id,by:-1) }
        snap("Move a task up.",0.85,"⌘ ↑")
        m.toggle(ticket.id)
        snap("One down.",1.05,"Space")
        m.edit(article,field:.note)
        m.draft.note = "Start with the photos from the north trail."
        snap("Leave yourself a next step.",1.65,"⌘ R")
        m.saveEdit()
        snap("The note stays with the task.",1.65,"⌘ Return")
        m.move(article.id,to:Day.offset(m.today,1))
        snap("Move it to tomorrow.",1.2,"⌘ →")
        m.go(Day.offset(m.today,1)); m.notice = ""
        snap("Pick up where you left off.",1.8,"→")
        m.go(m.today)
        m.mode = .report
        snap("Finished tasks make a weekly log.",1.7)
        m.go(Day.offset(m.today,1))
        m.beginStep(article.id)
        m.stepText = "Choose three photos"
        m.saveStep()
        m.stepText = "Check the trail names"
        snap("Break it into a couple of steps.",1.5,"⌘ Return")
        m.saveStep()
        m.cancelStep()
        m.changeStep(article.id,m.plan.entry(article.id)!.subtasks[0].id)
        snap("Check off one step at a time.",1.6)
        m.showSteps(article.id)
        m.selected = nil
        snap("Fold the details away.",1.3)
        m.input = "Call Jo UK time 3pm"
        snap("See London time in New York.",2)
        m.add()
        snap("Add it to Calendar if you like.",2.3)
        m.skipCalendar()
        snap("Or just keep it on your list.",1.6,"Esc")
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
