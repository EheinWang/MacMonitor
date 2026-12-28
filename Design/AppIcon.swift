import AppKit

let out = URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
for base in [16,32,128,256,512] {
    for scale in [1,2] {
        let n = base*scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,
            bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,
            colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        bitmap.size = NSSize(width:100,height:100)
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:bitmap)
        let bounds = NSRect(x:8,y:8,width:84,height:84)
        let tile = NSBezierPath(roundedRect:bounds,xRadius:19,yRadius:19)
        NSGradient(starting:NSColor(srgbRed:0.08,green:0.11,blue:0.2,alpha:1),
                   ending:NSColor(srgbRed:0.17,green:0.24,blue:0.36,alpha:1))!.draw(in:tile,angle:90)
        let wave = NSBezierPath()
        wave.move(to:NSPoint(x:21,y:46))
        for (x,y) in [(31,46),(41,72),(55,29),(65,54),(71,46),(79,46)] {
            wave.line(to:NSPoint(x:x,y:y))
        }
        wave.lineWidth = 6.5
        wave.lineJoinStyle = .round
        wave.lineCapStyle = .round
        NSColor(srgbRed:0.38,green:0.82,blue:1,alpha:1).setStroke()
        wave.stroke()
        NSColor(srgbRed:0.78,green:0.68,blue:1,alpha:1).setFill()
        NSBezierPath(ovalIn:NSRect(x:67,y:67,width:11,height:11)).fill()
        let file = "icon_\(base)x\(base)" + (scale == 2 ? "@2x" : "") + ".png"
        try bitmap.representation(using:.png,properties:[:])!.write(to:out.appendingPathComponent(file))
    }
}
