import AppKit

// Draw the sun at each target resolution to keep the menu-sized artwork crisp.
let root = URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
for side in [16,32,128,256,512] {
    for scale in [1,2] {
        let n = side*scale
        let pixels = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,
                                        hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:pixels)
        let unit = CGFloat(n)/1024
        NSGraphicsContext.current!.cgContext.scaleBy(x:unit,y:unit)
        let tile = NSBezierPath(roundedRect:NSRect(x:100,y:100,width:824,height:824),xRadius:187,yRadius:187)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowOffset = NSSize(width:0,height:-17*unit)
        shadow.shadowBlurRadius = 38*unit
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.22)
        shadow.set()
        NSColor.white.setFill()
        tile.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGradient(starting:NSColor(red:1,green:0.995,blue:0.96,alpha:1),
                   ending:NSColor(red:1,green:0.913,blue:0.813,alpha:1))!.draw(in:tile,angle:-90)
        let disc = NSBezierPath()
        disc.appendArc(withCenter:NSPoint(x:512,y:416),radius:172,startAngle:0,endAngle:180)
        disc.close()
        NSGradient(starting:NSColor(red:1,green:0.55,blue:0.13,alpha:1),
                   ending:NSColor(red:0.95,green:0.29,blue:0.07,alpha:1))!.draw(in:disc,angle:-90)
        let strokes = NSBezierPath()
        strokes.lineCapStyle = .round
        strokes.lineWidth = side < 32 ? 50 : 46
        let count = side < 32 ? 6 : 8
        for i in 0...count {
            let a = Double.pi * Double(i) / Double(count)
            strokes.move(to: NSPoint(x:512+cos(a)*236,y:416+sin(a)*236))
            strokes.line(to: NSPoint(x:512+cos(a)*318,y:416+sin(a)*318))
        }
        strokes.move(to:NSPoint(x:310,y:303))
        strokes.line(to:NSPoint(x:714,y:303))
        NSColor(red:0.96,green:0.342,blue:0.095,alpha:1).setStroke()
        strokes.stroke()
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(side)x\(side)" + (scale == 2 ? "@2x" : "") + ".png"
        try pixels.representation(using:.png,properties:[:])!.write(to:root.appendingPathComponent(name))
    }
}

// ICNS stores modern RGBA icons as PNG payloads with big-endian record lengths.
func record(_ type:String, _ payload:Data) -> Data {
    var data = Data(type.utf8)
    var length = UInt32(payload.count + 8).bigEndian
    withUnsafeBytes(of:&length) { data.append(contentsOf:$0) }
    data.append(payload)
    return data
}
if CommandLine.arguments.count > 2 {
    var icons = Data()
    for (side,normal,retina) in [(16,"icp4","ic11"),(32,"icp5","ic12"),(128,"ic07","ic13"),(256,"ic08","ic14"),(512,"ic09","ic10")] {
        let prefix = "icon_\(side)x\(side)"
        for (code,suffix) in [(normal,".png"),(retina,"@2x.png")] {
            let png = try Data(contentsOf:root.appendingPathComponent(prefix + suffix))
            icons.append(record(code,png))
        }
    }
    try record("icns",icons).write(to:URL(fileURLWithPath:CommandLine.arguments[2]))
}
