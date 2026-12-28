// Run with swift Preview.swift. All displayed values are layout fixtures.
import AppKit
_ = NSApplication.shared
typealias C = NSColor
typealias F = CGFloat
func rgb(_ n: Int) -> C {
    C(srgbRed:F(n>>16)/255, green:F(n>>8 & 255)/255, blue:F(n & 255)/255, alpha:1)
}
func rect(_ x:F,_ y:F,_ w:F,_ h:F,_ c:C,_ radius:F=0) {
    c.setFill()
    NSBezierPath(roundedRect:NSRect(x:x,y:y,width:w,height:h),xRadius:radius,yRadius:radius).fill()
}
func label(_ s:String,_ x:F,_ y:F,_ size:F,_ c:C,_ weight:NSFont.Weight = .medium,_ right:Bool=false) {
    let font = NSFont.monospacedDigitSystemFont(ofSize:size,weight:weight)
    let style:[NSAttributedString.Key:Any] = [.font:font,.foregroundColor:c]
    let dim = (s as NSString).size(withAttributes:style)
    (s as NSString).draw(at:NSPoint(x:right ? x-dim.width : x,y:y-dim.height/2),withAttributes:style)
}
func symbol(_ name:String,_ x:F,_ y:F,_ w:F,_ h:F,_ c:C) {
    let img = NSImage(systemSymbolName:name,accessibilityDescription:nil)!
    let r = NSRect(x:x,y:y-h/2,width:w,height:h)
    let icon=NSImage(size:r.size)
    icon.lockFocus()
    let box=NSRect(origin:.zero,size:r.size)
    img.draw(in:box)
    c.setFill()
    box.fill(using:.sourceIn)
    icon.unlockFocus()
    icon.draw(in:r)
}
let cpu:[F] = [8,12,9,32,18,23,42,29,36,21,19,25,63,49,86,58,65,44,24,34,15,20,9,12,26,22,40,31,38,55,35,29,41,24,37]
let gpu:[F] = [4,8,7,13,9,8,14,7,13,31,21,46,34,24,13,18,9,12,5,8,5,7,17,58,37,69,52,39,35,20,32,27,11,16,24]
func chart(_ values:[F],_ x:F,_ y:F,_ w:F,_ h:F,_ color:C) {
    let line = NSBezierPath()
    for (i,v) in values.enumerated() {
        let p = NSPoint(x:x+w*F(i)/F(values.count-1),y:y+h*v/100)
        if i==0 {line.move(to:p)} else {line.line(to:p)}
    }
    line.lineJoinStyle = .round
    line.lineWidth=0.85
    color.setStroke()
    line.stroke()
    line.line(to:.init(x:x+w,y:y));line.line(to:.init(x:x,y:y));line.close()
    color.withAlphaComponent(color.alphaComponent * 0.26).setFill();line.fill()
}


let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:2160,pixelsHigh:928,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
rep.size=NSSize(width:540,height:232)
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:rep)!
let ink=rgb(0x182231), muted=rgb(0x566579)
rect(0,0,540,232,rgb(0xeff2f6))
func row(_ y:F, compact:Bool) {
    let fg=compact ? ink : C.white
    let blue=rgb(compact ? 0x0069b8:0x65cdff)
    let violet=rgb(compact ? 0x7139bf:0xc5abff)
    let green=rgb(compact ? 0x0c9252:0x55e58e)
    let orange=rgb(compact ? 0xa94810:0xffb47b)
    let span:F=compact ? 78:94
    let width = span*2+172
    let x:F=24
    label(compact ? "B    紧凑叠图" : "A    双行分区",x,y+32,11,ink,.semibold)
    label("\(Int(width)) pt",516,y+32,10,muted,.medium,true)
    rect(14,y-17,512,34,compact ? .white:rgb(0x182537),7)
    func divider(_ p:F) {rect(p,y-8,0.5,16,fg.withAlphaComponent(0.22))}
    func chip(_ name:String,_ p:F,_ temp:String,_ watts:String,_ percent:String,_ data:[F],_ accent:C) {
        if compact {
            chart(data,p,y-10,40,17,accent.withAlphaComponent(0.36))
            label(name,p+1,y+5.5,8,accent,.bold)
            label(percent,p+1,y-3.5,12,fg,.bold)
            label(temp,p+69,y+5.5,9.5,fg,.semibold,true)
            label(watts,p+69,y-5,9,fg,.medium,true)
        } else {
            label(name,p,y+5.5,9,accent,.bold)
            label(temp,p+47,y+5.5,9.5,fg,.semibold,true)
            label(watts,p+84,y+5.5,9.5,fg,.medium,true)
            chart(data,p,y-10,55,10,accent)
            label(percent,p+84,y-5,10,fg,.bold,true)
        }
        divider(p+span-5)
    }
    chip("CPU",x,"62°","4.8W","37%",cpu,blue)
    chip("GPU",x+span,"51°","1.6W","24%",gpu,violet)
    let p=x+2*span
    rect(p+2,y+2,6.5,6.5,green,3.25)
    label("RAM",p+12,y+5.5,8.5,fg,.semibold)
    symbol("bolt.fill",p,y-5.5,7,10,fg)
    label("12.7W",p+39,y-5,9,fg,.semibold,true)
    divider(p+44)
    let s=p+50
    label("R",s,y+5.5,9,blue,.bold)
    label("W",s-1,y-5,9,orange,.bold)
    label("86 MB/s",s+51,y+5.5,9.5,fg,.medium,true)
    label("14 MB/s",s+51,y-5,9.5,fg,.medium,true)
    divider(s+57)
    let n=s+63
    label("↑",n,y+5.5,10,orange,.bold)
    label("↓",n,y-5,10,blue,.bold)
    label("320 KB/s",p+172,y+5.5,9.5,fg,.medium,true)
    label("8.5 MB/s",p+172,y-5,9.5,fg,.medium,true)
    symbol("wifi",414,y,17,14,fg)
    symbol("battery.75percent",442,y,23,12,fg)
    label("12:48",515,y,12,fg,.semibold,true)
}
row(177,compact:false)
row(98,compact:true)
label("R  读取     W  写入       ↑  上传     ↓  下载",24,53,10,ink,.semibold)
label("圆点表示内存压力，温度数字随整机热状态变色。",24,31,10,muted)
label("示例数据   /   22 pt",516,31,9,muted,.medium,true)
try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"MenuLayouts.png"))
