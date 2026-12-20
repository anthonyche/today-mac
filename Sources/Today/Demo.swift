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
        let dark = ProcessInfo.processInfo.environment["TODAY_DEMO_DARK"] == "1"
        NSApp.appearance = NSAppearance(named:dark ? .darkAqua : .aqua)
        let m = Model(book:nil,now:"2026-12-19")
        m.shortcut = .optionSpace
        m.localZone = { TimeZone(identifier:"America/New_York")! }
        m.reference = { ISO8601DateFormatter().date(from:"2026-12-19T17:00:00Z")! }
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

        m.input = "Submit paper due Jan 10 23:59 AoE"
        snap("Type the deadline as it appears in the call for papers.",1.85,"⌥ Space")
        m.add()
        let paper = m.todayEntries[0]
        let id = paper.id
        precondition(m.offer == nil && m.status(paper.deadline!)?.days == 23)
        m.selected = nil
        snap("Jan 10, 23:59 AoE is Jan 11, 06:59 in New York.",1.6,"↩")
        m.beginStep(id)
        m.stepText = "Rerun the baseline due today"
        m.saveStep()
        m.stepText = "Revise Figure 3 due Dec 22"
        m.saveStep()
        m.stepText = "Upload the final PDF"
        m.saveStep()
        m.cancelStep()
        m.selected = nil
        snap("Give each step its own deadline, if it needs one.",1.55,"⌘ ↩")
        m.changeStep(id,m.todayEntries[0].subtasks[0].id)
        m.selected = id
        snap("One experiment done.",1.15)
        m.edit(m.plan.entry(id)!,field:.note)
        m.draft.note = "Check the outlier in Figure 3."
        snap("Leave a note for tomorrow.",1.45,"⌘ R")
        m.saveEdit()
        m.selected = id
        m.notice = ""
        snap("Move the work to tomorrow. The deadline stays put.",1.75,"⌘ →")
        m.move(id,to:"2026-12-20")
        m.reference = { ISO8601DateFormatter().date(from:"2026-12-20T14:00:00Z")! }
        m.todayChanged("2026-12-20")
        m.go(m.today)
        m.selected = nil
        m.notice = ""
        let morning = m.todayEntries[0]
        precondition(morning.deadline == paper.deadline && m.status(morning.deadline!)?.days == 22)
        precondition(morning.subtasks[0].done && morning.note == "Check the outlier in Figure 3.")
        snap("The next morning, pick up where you left off.",2.2,"⌥ Space")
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
