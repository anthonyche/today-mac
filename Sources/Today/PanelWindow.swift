import AppKit

// Keep sizes in points. Never persist a screen origin or a temporary clamp
// applied when the panel opens on a smaller display.
struct PanelLayout {
    static let standard = CGSize(width:528,height:564)
    static let minimum = CGSize(width:448,height:400)

    static func centered(_ size: CGSize, in area: CGRect) -> CGRect {
        func fit(_ proposed: CGFloat, _ fallback: CGFloat, _ lower: CGFloat, _ limit: CGFloat) -> CGFloat {
            let value = proposed.isFinite && proposed > 0 ? proposed.rounded() : fallback
            return min(max(1,limit-32),max(lower,value))
        }
        let w = fit(size.width,standard.width,minimum.width,area.width)
        let h = fit(size.height,standard.height,minimum.height,area.height)
        return CGRect(x:(area.midX-w/2).rounded(),y:(area.midY-h/2).rounded(),width:w,height:h)
    }

    // Use screen coordinates throughout a drag. The window's origin moves
    // under the pointer as its opposite edge mirrors the dragged edge.
    struct Drag {
        let start: CGPoint
        let size: CGSize
        let area: CGRect
        let direction: CGVector

        func frame(at point: CGPoint) -> CGRect {
            let w = size.width + 2 * direction.dx * (point.x-start.x)
            let h = size.height + 2 * direction.dy * (point.y-start.y)
            return PanelLayout.centered(CGSize(width:max(1,w),height:max(1,h)),in:area)
        }
    }
}

final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    func place(_ size: CGSize, on display: NSScreen?) {
        guard let screen = display ?? self.screen ?? NSScreen.main else { return }
        let target = PanelLayout.centered(size,in:screen.visibleFrame)
        if frame != target { setFrame(target,display:true) }
    }
}

// Only the outer rim handles resizing. All other events, including task
// drags and text selection, go to the SwiftUI content unchanged.
final class PanelSurface: NSView {
    var onResize: ((CGSize) -> Void)?
    private var drag: PanelLayout.Drag?

    private var handles: [(CGRect, CGVector)] {
        let w = bounds.width, h = bounds.height
        let c: CGFloat = 19, e: CGFloat = 6
        return [
            (CGRect(x:0,y:c,width:e,height:h-2*c), CGVector(dx:-1,dy:0)),
            (CGRect(x:w-e,y:c,width:e,height:h-2*c), CGVector(dx:1,dy:0)),
            (CGRect(x:c,y:0,width:w-2*c,height:e), CGVector(dx:0,dy:-1)),
            (CGRect(x:c,y:h-e,width:w-2*c,height:e), CGVector(dx:0,dy:1)),
            (CGRect(x:0,y:0,width:c,height:c), CGVector(dx:-1,dy:-1)),
            (CGRect(x:w-c,y:0,width:c,height:c), CGVector(dx:1,dy:-1)),
            (CGRect(x:0,y:h-c,width:c,height:c), CGVector(dx:-1,dy:1)),
            (CGRect(x:w-c,y:h-c,width:c,height:c), CGVector(dx:1,dy:1))
        ]
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        for (rect,vector) in handles {
            var cursor: NSCursor = vector.dx == 0 ? .resizeUpDown : .resizeLeftRight
            #if compiler(>=6.0)
            if #available(macOS 15.0, *) {
                let position: NSCursor.FrameResizePosition
                switch (vector.dx,vector.dy) {
                case (-1,0): position = .left
                case (1,0): position = .right
                case (0,-1): position = .bottom
                case (0,1): position = .top
                case (-1,-1): position = .bottomLeft
                case (1,-1): position = .bottomRight
                case (-1,1): position = .topLeft
                default: position = .topRight
                }
                cursor = .frameResize(position:position,directions:.all)
            }
            #endif
            addCursorRect(rect,cursor:cursor)
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point,from:superview)
        if handles.contains(where:{ $0.0.contains(local) }) { return self }
        return super.hitTest(point)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        drag = nil
        let point = convert(event.locationInWindow,from:nil)
        guard let window, let area = window.screen?.visibleFrame,
              let (_,vector) = handles.first(where:{ $0.0.contains(point) }) else {
            super.mouseDown(with:event)
            return
        }
        drag = PanelLayout.Drag(start:window.convertPoint(toScreen:event.locationInWindow),
                                size:window.frame.size,area:area,direction:vector)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let window, let drag else { super.mouseDragged(with:event); return }
        let target = drag.frame(at:window.convertPoint(toScreen:event.locationInWindow))
        if window.frame != target { window.setFrame(target,display:true) }
    }

    override func mouseUp(with event: NSEvent) {
        guard let window, let drag else { super.mouseUp(with:event); return }
        self.drag = nil
        window.invalidateCursorRects(for:self)
        if window.frame.size != drag.size { onResize?(window.frame.size) }
    }
}
