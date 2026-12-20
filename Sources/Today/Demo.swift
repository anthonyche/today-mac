#if DEBUG
import SwiftUI
import AppKit
import TodayCore
import ImageIO
import UniformTypeIdentifiers

/// Capture the real SwiftUI panel with sample tasks. No desktop capture,
/// notebook access, external meetings or Calendar writes.
@MainActor
enum Demo {
    private static let canvas = NSSize(width:676,height:698)
    private static let panelSize = NSSize(width:610,height:570)
    private static let ink = NSColor(srgbRed:0.16,green:0.16,blue:0.15,alpha:1)
    private static let sage = NSColor(srgbRed:0.14,green:0.40,blue:0.36,alpha:1)
    private static let note = "Slide 6 — add the demo link."

    private static func serif(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSFont {
        let system = NSFont.systemFont(ofSize:size,weight:weight)
        return system.fontDescriptor.withDesign(.serif).flatMap { NSFont(descriptor:$0,size:size) } ?? system
    }

    private static func line(_ text: String, _ font: NSFont, _ color: NSColor,
                             x: CGFloat, y: CGFloat, center: Bool = false, tracking: CGFloat = 0) {
        let run = NSAttributedString(string:text,attributes:[.font:font,.foregroundColor:color,.kern:tracking])
        run.draw(at:NSPoint(x:x - (center ? run.size().width/2 : 0),y:y))
    }

    private static func scene(_ stamp: String, _ caption: String, panel: CGImage,
                              shortcut: String?, morning: Bool, underline: CGFloat) -> CGImage {
        let scale: CGFloat = 2
        let frame = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(canvas.width*scale),
                                     pixelsHigh:Int(canvas.height*scale),bitsPerSample:8,samplesPerPixel:4,
                                     hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:frame)
        NSGraphicsContext.current!.cgContext.scaleBy(x:scale,y:scale)
        NSGraphicsContext.current!.imageInterpolation = .high
        let bounds = NSRect(origin:.zero,size:canvas)
        let base = morning ? NSColor(srgbRed:0.885,green:0.928,blue:0.915,alpha:1)
                           : NSColor(srgbRed:0.944,green:0.926,blue:0.889,alpha:1)
        base.setFill()
        bounds.fill()

        let box = NSRect(x:(canvas.width-panelSize.width)/2,y:25,
                         width:panelSize.width,height:panelSize.height)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowBlurRadius = 20
        shadow.shadowOffset = .init(width:0,height:-6)
        shadow.shadowColor = ink.withAlphaComponent(0.19)
        shadow.set()
        NSGraphicsContext.current!.cgContext.draw(panel,in:box)
        NSGraphicsContext.restoreGraphicsState()

        // Keep the note in the same place across the cut to Wednesday.
        if underline > 0 {
            let length = (note as NSString).size(withAttributes:[.font:NSFont.systemFont(ofSize:13)]).width
            let pen = NSBezierPath()
            let start = NSPoint(x:box.minX+74,y:box.maxY-223)
            pen.move(to:start)
            for i in 1...Int(underline*80) {
                let t = CGFloat(i)/80
                pen.line(to:NSPoint(x:start.x+t*length,y:start.y+sin(t*7.6)*1.1+t))
            }
            pen.lineWidth = 1.8
            pen.lineCapStyle = .round
            NSColor(srgbRed:0.86,green:0.36,blue:0.13,alpha:0.8).setStroke()
            pen.stroke()
        }
        // Hints live in the caption area, outside the real app window.
        let stampFont = NSFont.monospacedSystemFont(ofSize:13,weight:.semibold)
        let stampWidth = (stamp as NSString).size(withAttributes:[.font:stampFont,.kern:1.1]).width
        let center = canvas.width/2 - (shortcut == nil ? 0 : 32)
        line(stamp,stampFont,sage,x:center,y:canvas.height-41,center:true,tracking:1.1)
        if let shortcut {
            let key = NSRect(x:center+stampWidth/2+12,y:canvas.height-45,width:52,height:24)
            sage.withAlphaComponent(0.10).setFill()
            NSBezierPath(roundedRect:key,xRadius:6,yRadius:6).fill()
            line(shortcut,.systemFont(ofSize:14,weight:.semibold),sage,x:key.midX,y:key.midY-9,center:true)
        }
        line(caption,serif(26,.medium),ink,x:canvas.width/2,y:canvas.height-84,center:true,tracking:-0.55)
        NSGraphicsContext.restoreGraphicsState()
        return frame.cgImage!
    }

    static func render(into folder: URL) throws {
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        let dark = ProcessInfo.processInfo.environment["TODAY_DEMO_DARK"] == "1"
        NSApp.appearance = NSAppearance(named:dark ? .darkAqua : .aqua)
        let m = Model(book:nil,now:"2027-01-12")
        m.shortcut = .optionSpace
        m.localZone = { TimeZone(identifier:"America/New_York")! }
        m.reference = { ISO8601DateFormatter().date(from:"2027-01-12T18:45:00Z")! }

        // Render at Retina resolution even when building on a 1x display.
        let rect = NSRect(x:0,y:0,width:panelSize.width*2,height:panelSize.height*2)
        var regions = [ListRegion:CGRect]()
        func panel(_ drag: RowDrag? = nil) -> some View {
            Panel(m:m,sampleDrag:drag)
                .onPreferenceChange(ListFrames.self) { regions = $0 }
                .environment(\.displayScale,2).frame(width:panelSize.width,height:panelSize.height)
                .scaleEffect(2).frame(width:rect.width,height:rect.height)
        }
        let host = NSHostingView(rootView:panel())
        let window = NSWindow(contentRect:rect,styleMask:.borderless,backing:.buffered,defer:false)
        window.isOpaque = false
        window.backgroundColor = .clear
        host.sizingOptions = []
        window.contentView = host
        host.frame = rect
        func capture() -> CGImage {
            RunLoop.main.run(until:Date().addingTimeInterval(0.10))
            host.layoutSubtreeIfNeeded()
            func sharpen(_ layer: CALayer) {
                // Redraw only low-resolution layers with their own drawing delegate.
                // Invalidating pre-rendered symbols can otherwise erase their images.
                if layer.contentsScale < 2, layer.delegate != nil {
                    layer.contentsScale = 2
                    layer.setNeedsDisplay()
                }
                layer.sublayers?.forEach(sharpen)
            }
            if let layer = host.layer { sharpen(layer) }
            host.displayIfNeeded()
            let rep = host.bitmapImageRepForCachingDisplay(in:rect)!
            host.cacheDisplay(in:rect,to:rep)
            return rep.cgImage!
        }
        var frames: [(CGImage,Double)] = []
        func hold(_ stamp: String, _ caption: String, _ seconds: Double, _ panel: CGImage,
                  shortcut: String? = nil, morning: Bool = false, underline: CGFloat = 0) {
            frames.append((scene(stamp,caption,panel:panel,shortcut:shortcut,morning:morning,underline:underline),seconds))
        }

        // A deadline, a timed call and an errand fit on the same list.
        m.plan = Plan([Day.later:[Entry("Order a new desk lamp"),Entry("Plan the weekend")]])
        m.input = "Finish the slides due Friday"
        m.add()
        let slides = m.todayEntries[0]
        precondition(slides.title == "Finish the slides" && slides.deadline?.day == "2027-01-15")
        precondition(m.status(slides.deadline!)?.days == 3 && m.offer == nil)
        m.input = "Call Jo 2pm https://zoom.us/j/000000000"
        m.add()
        precondition(m.todayEntries.last?.time == "14:00")
        m.skipCalendar()
        let call = m.todayEntries.last!
        m.prioritize(call.id,.both)
        m.input = "Return library books"
        m.add()
        let books = m.todayEntries.last!
        m.focus = nil
        let afternoon = "TUESDAY   1:45 PM"
        hold(afternoon,"The call’s at 2. The slides are due Friday.",2.1,capture())

        // One decision before the call. Read the actual row and quadrant frames
        // again after each drop because the Unsorted section changes height.
        m.displayMatrix(true)
        let choice = "The books can wait. I’ll start the slides."
        func matrix(_ duration: Double) {
            hold(afternoon,choice,duration,capture(),shortcut:"⌘ 2")
        }
        matrix(0.75)
        func sort(_ item: Entry, into quadrant: Quadrant, duration: Double) {
            guard let row = regions[.row(item.id)], let target = regions[.quadrant(quadrant)] else {
                fatalError("Could not measure the Matrix")
            }
            let start = CGPoint(x:row.minX+122,y:row.midY)
            let end = CGPoint(x:target.maxX-106,y:target.maxY-14)
            precondition(target.contains(end) && m.plan.entry(item.id)?.quadrant == nil)
            for i in 0...9 {
                let t = CGFloat(i)/9
                let u = t*t*(3-2*t)
                // Curve down toward the lower quadrant, across toward the upper one.
                let arc: CGFloat = quadrant == .neither ? -36 : 18
                let point = CGPoint(x:start.x+(end.x-start.x)*u, y:start.y+(end.y-start.y)*u-arc*sin(t * .pi))
                host.rootView = panel(RowDrag(id:item.id,point:point))
                matrix(i == 9 ? 0.20 : 0.06)
            }
            host.rootView = panel()
            precondition(m.drop(item.id,before:nil,on:m.page,quadrant:quadrant))
            precondition(m.plan.entry(item.id)?.quadrant == quadrant)
            m.selected = nil
            matrix(duration)
        }
        sort(books,into:.neither,duration:0.5)
        sort(slides,into:.important,duration:1.45)
        m.displayMatrix(false)
        m.toggleNow(slides.id)
        precondition(m.activeEntries.first?.id == slides.id && m.todayEntries.count == 3)

        // Show the actual note field, then the saved line under its task.
        m.reference = { ISO8601DateFormatter().date(from:"2027-01-12T18:59:00Z")! }
        let pause = "TUESDAY   1:59 PM", thought = "A quick note before I join."
        m.select(slides.id)
        hold(pause,thought,0.76,capture(),shortcut:"⌘ R")
        m.edit(m.plan.entry(slides.id)!,field:.note)
        hold(pause,thought,0.18,capture(),shortcut:"⌘ R")
        for n in stride(from:2,to:note.count,by:2) {
            m.draft.note = String(note.prefix(n))
            hold(pause,thought,n == 8 ? 0.19 : 0.08,capture(),shortcut:"⌘ R")
        }
        m.draft.note = note
        hold(pause,thought,0.81,capture(),shortcut:"⌘ R")
        m.saveEdit()
        precondition(m.plan.entry(slides.id)?.note == note && m.selected == slides.id)
        let saved = capture()
        let move = "I’ll finish the slides tomorrow."
        hold(pause,move,0.35,saved,shortcut:"⌘ →")
        for i in 1...5 { hold(pause,move,0.06,saved,shortcut:"⌘ →",underline:CGFloat(i)/5) }
        hold(pause,move,1.29,saved,shortcut:"⌘ →",underline:1)

        let next = "2027-01-13"
        precondition(m.move(slides.id,to:next))
        for e in m.todayEntries { m.toggle(e.id,reduceMotion:true) }
        m.reference = { ISO8601DateFormatter().date(from:"2027-01-13T14:10:00Z")! }
        m.todayChanged(next)
        m.go(next)
        m.notice = ""
        m.input = "Send Jo the slides"
        m.add()
        m.input = "Team meeting 11am"
        m.add()
        m.skipCalendar()
        m.focus = nil
        let item = m.todayEntries[0]
        precondition(item.id == slides.id && item.deadline == slides.deadline && item.quadrant == .important)
        precondition(m.status(item.deadline!)?.days == 2 && item.note == note && m.pending.isEmpty)
        hold("WEDNESDAY   9:10 AM","Back to slide 6. Still due Friday.",2.65,capture(),morning:true,underline:1)

        let target = folder.appendingPathComponent("demo.gif")
        guard let dest = CGImageDestinationCreateWithURL(target as CFURL,UTType.gif.identifier as CFString,frames.count,nil) else { fatalError() }
        CGImageDestinationSetProperties(dest,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFLoopCount:0]] as CFDictionary)
        for (i,frame) in frames.enumerated() {
            let props = [kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFDelayTime:frame.1]]
            CGImageDestinationAddImage(dest,frame.0,props as CFDictionary)
            let png = NSBitmapImageRep(cgImage:frame.0)
            try png.representation(using:.png,properties:[:])?.write(to:folder.appendingPathComponent("preview-\(i+1).png"))
        }
        guard CGImageDestinationFinalize(dest) else { fatalError("Could not encode demo") }
        print("Rendered \(frames.count) frames in \(folder.path)")
    }
}
#endif
