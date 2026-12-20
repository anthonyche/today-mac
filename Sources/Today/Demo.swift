#if DEBUG
import SwiftUI
import AppKit
import TodayCore
import ImageIO
import UniformTypeIdentifiers

/// A small sample document sits behind the real SwiftUI window. Everything
/// is rendered offscreen. No desktop capture, notebook or Calendar access.
@MainActor
enum Demo {
    private static let canvas = NSSize(width:688,height:564)
    private static let panelSize = NSSize(width:538,height:436)
    private static let ink = NSColor(srgbRed:0.16,green:0.16,blue:0.15,alpha:1)
    private static let sage = NSColor(srgbRed:0.14,green:0.40,blue:0.36,alpha:1)
    private static let accent = NSColor(srgbRed:0.83,green:0.32,blue:0.13,alpha:1)
    private static let muted = NSColor(srgbRed:0.38,green:0.39,blue:0.37,alpha:1)

    private static func serif(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSFont {
        let system = NSFont.systemFont(ofSize:size,weight:weight)
        return system.fontDescriptor.withDesign(.serif).flatMap { NSFont(descriptor:$0,size:size) } ?? system
    }

    private static func line(_ text: String, _ font: NSFont, _ color: NSColor,
                             x: CGFloat, y: CGFloat, center: Bool = false, tracking: CGFloat = 0) {
        let run = NSAttributedString(string:text,attributes:[.font:font,.foregroundColor:color,.kern:tracking])
        run.draw(at:NSPoint(x:x - (center ? run.size().width/2 : 0),y:y))
    }

    private static func rule(_ a: NSPoint, _ b: NSPoint, color: NSColor, width: CGFloat = 1) {
        let p = NSBezierPath()
        p.move(to:a)
        p.line(to:b)
        p.lineWidth = width
        color.setStroke()
        p.stroke()
    }

    // Figure 3 is the reason for the pickup note. The hand-drawn circle
    // belongs to the sample manuscript, never to the Today UI.
    private static func manuscript(_ progress: CGFloat) {
        let sheet = NSRect(x:34,y:-28,width:620,height:491)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = ink.withAlphaComponent(0.09)
        shadow.shadowOffset = .init(width:0,height:-5)
        shadow.shadowBlurRadius = 15
        shadow.set()
        NSColor(srgbRed:1,green:0.998,blue:0.974,alpha:1).setFill()
        sheet.fill()
        NSGraphicsContext.restoreGraphicsState()
        let small = NSFont.systemFont(ofSize:11.5,weight:.medium)
        line("WORKING PAPER",small,muted,x:87,y:411,tracking:1.7)
        line("04",small,muted,x:582,y:411)
        rule(.init(x:87,y:402),.init(x:601,y:402),color:ink.withAlphaComponent(0.17))
        line("How the city rides after dark",serif(28,.medium),ink,x:87,y:348,tracking:-0.6)
        line("The last trains leave just before midnight. Most bike stations see",serif(16),muted,x:87,y:316)
        line("a steady decline in departures as the evening winds down.",serif(16),muted,x:87,y:293)
        let hours = ["9 pm","10 pm","11 pm","Midnight","1 am","2 am","3 am"]
        let points = [71,54,43,108,24,17,12].enumerated().map { i,v in
            NSPoint(x:128 + CGFloat(i)*74,y:103 + CGFloat(v)*1.29)
        }
        for n in [0,40,80,120] {
            let y = 103 + CGFloat(n)*1.29
            rule(.init(x:119,y:y),.init(x:601,y:y),color:ink.withAlphaComponent(0.1))
            line("\(n)",small,muted,x:96,y:y-7,center:true)
        }
        let graph = NSBezierPath()
        graph.move(to:points[0])
        for p in points.dropFirst() { graph.line(to:p) }
        graph.lineWidth = 2.6
        graph.lineJoinStyle = .round
        sage.setStroke()
        graph.stroke()
        for (i,p) in points.enumerated() {
            let size: CGFloat = i == 3 ? 5.5 : 3.5
            (i == 3 ? accent : sage).setFill()
            NSBezierPath(ovalIn:NSRect(x:p.x-size,y:p.y-size,width:2*size,height:2*size)).fill()
            line(hours[i],small,i == 3 ? accent : muted,x:p.x,y:79,center:true)
        }
        if progress > 0 {
            let mark = NSBezierPath()
            let p = points[3]
            for i in 0...Int(progress*96) {
                let t = CGFloat(i)*0.074 + 0.9
                let at = NSPoint(x:p.x+(23-0.04*CGFloat(i))*cos(t),y:p.y+18*sin(t)+4*cos(t))
                if i == 0 { mark.move(to:at) } else { mark.line(to:at) }
            }
            mark.lineWidth = 2.3
            mark.lineCapStyle = .round
            accent.setStroke()
            mark.stroke()
        }
        line("Figure 3.",serif(15,.bold),ink,x:87,y:34)
        line("Bicycle trips by hour of departure.",serif(15),muted,x:159,y:34)
    }

    private static func scene(_ stamp: String, _ caption: String, panel: CGImage?,
                              visibility: CGFloat = 1, circle: CGFloat = 0, underline: CGFloat = 0) -> CGImage {
        let scale: CGFloat = 2
        let frame = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(canvas.width*scale),
                                     pixelsHigh:Int(canvas.height*scale),bitsPerSample:8,samplesPerPixel:4,
                                     hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:frame)
        NSGraphicsContext.current!.cgContext.scaleBy(x:scale,y:scale)
        NSGraphicsContext.current!.imageInterpolation = .high
        let bounds = NSRect(origin:.zero,size:canvas)
        let base = NSColor(srgbRed:0.93,green:0.917,blue:0.884,alpha:1)
        base.setFill()
        bounds.fill()
        manuscript(circle)
        if let panel {
            base.withAlphaComponent(visibility*0.81).setFill()
            bounds.fill()
            let box = NSRect(x:(canvas.width-panelSize.width)/2,y:25-9*(1-visibility),
                             width:panelSize.width,height:panelSize.height)
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowBlurRadius = 21
            shadow.shadowOffset = .init(width:0,height:-6)
            shadow.shadowColor = ink.withAlphaComponent(0.21)
            shadow.set()
            NSGraphicsContext.current!.cgContext.setAlpha(visibility)
            NSGraphicsContext.current!.cgContext.draw(panel,in:box)
            NSGraphicsContext.restoreGraphicsState()
        }
        // Editorial annotation in the film, echoing the circle on the paper.
        if underline > 0 {
            let pen = NSBezierPath()
            for i in 0...Int(underline*80) {
                let t = CGFloat(i)/80
                let pt = NSPoint(x:148 + t*278,y:237.5 + sin(t * 7.6) * 1.3 + t)
                if i == 0 { pen.move(to:pt) } else { pen.line(to:pt) }
            }
            pen.lineWidth = 2
            pen.lineCapStyle = .round
            accent.withAlphaComponent(0.78).setStroke()
            pen.stroke()
        }
        line(stamp,.monospacedSystemFont(ofSize:13,weight:.semibold),sage,
             x:canvas.width/2,y:523,center:true,tracking:1.1)
        line(caption,serif(26,.medium),ink,x:canvas.width/2,y:480,center:true,tracking:-0.55)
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
        m.reference = { ISO8601DateFormatter().date(from:"2027-01-12T18:40:00Z")! }

        // Render at Retina resolution even when building on a 1x display.
        let rect = NSRect(x:0,y:0,width:panelSize.width*2,height:panelSize.height*2)
        let view = Panel(m:m).environment(\.displayScale,2).frame(width:panelSize.width,height:panelSize.height)
            .scaleEffect(2).frame(width:rect.width,height:rect.height)
        let host = NSHostingView(rootView:view)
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
        func hold(_ stamp: String,_ caption: String,_ seconds: Double,_ panel: CGImage?,
                  alpha: CGFloat = 1,ring: CGFloat = 0,underline: CGFloat = 0) {
            frames.append((scene(stamp,caption,panel:panel,visibility:alpha,circle:ring,underline:underline),seconds))
        }

        // A single list can hold an appointment, a deadline and a loose errand.
        m.plan = Plan([Day.later:[Entry("Plan a weekend ride"),Entry("Browse used bikes")]])
        m.input = "Revise the paper due next Friday"
        m.add()
        let paper = m.todayEntries[0]
        precondition(paper.deadline?.day == "2027-01-15" && m.offer == nil)
        m.input = "Call Jo 2pm https://zoom.us/j/000000000"
        m.add()
        m.skipCalendar()
        m.input = "Return library books"
        m.add()
        m.toggleNow(paper.id)
        m.focus = nil
        let first = capture()
        let start = "TUESDAY   1:40 PM", plan = "The call’s at 2. The paper’s due Friday."
        hold(start,plan,2.45,first)

        let pause = "TUESDAY   1:59 PM", question = "Wait. Why the spike at midnight?"
        for a in [0.80,0.42,0.13] { hold(pause,question,0.05,first,alpha:a) }
        hold(pause,question,0.64,nil)
        for i in 1...6 { hold(pause,question,0.065,nil,ring:CGFloat(i)/6) }
        hold(pause,question,1.23,nil,ring:1)

        let note = "Fig. 3 — check for duplicate rides at midnight."
        m.edit(m.plan.entry(paper.id)!,field:.note)
        m.draft.note = note
        m.saveEdit()
        m.selected = nil
        let saved = capture()
        let thought = "One line before I join the call."
        for a in [0.17,0.55,0.87] { hold(pause,thought,0.05,first,alpha:a,ring:1) }
        hold(pause,thought,0.43,first,ring:1)
        hold(pause,thought,0.37,saved,ring:1)
        for i in 1...5 { hold(pause,thought,0.06,saved,ring:1,underline:CGFloat(i)/5) }
        hold(pause,thought,1.85,saved,ring:1,underline:1)

        let next = "2027-01-13"
        precondition(m.move(paper.id,to:next))
        for e in m.todayEntries { m.toggle(e.id,reduceMotion:true) }
        m.reference = { ISO8601DateFormatter().date(from:"2027-01-13T14:10:00Z")! }
        m.todayChanged(next)
        m.go(next)
        m.notice = ""
        m.input = "Send Jo the draft"
        m.add()
        m.input = "Lab meeting 11am"
        m.add()
        m.skipCalendar()
        m.focus = nil
        let morning = m.todayEntries[0]
        precondition(morning.deadline == paper.deadline && m.status(morning.deadline!)?.days == 2)
        precondition(morning.note == note && m.pending.isEmpty)
        let resume = capture()
        hold("WEDNESDAY   9:10 AM","I know exactly where to start.",3.15,resume,ring:1,underline:1)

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
