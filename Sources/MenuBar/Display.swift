import AppKit
import MonitorCore

enum Group: String, CaseIterable {
    case cpu, gpu, system, disk, network
    var name: String {
        switch self {
        case .cpu: "CPU"
        case .gpu: "GPU"
        case .system: "内存压力和整机功耗"
        case .disk: "磁盘读写"
        case .network: "网络上下行"
        }
    }
    var width: CGFloat {
        switch self {
        case .cpu, .gpu: 94
        case .system: 50
        case .disk: 60
        case .network: 62
        }
    }
}

func watts(_ value: Double?) -> String {
    guard let value else { return "–" }
    if value > 0 && value < 0.01 { return "<.01W" }
    return String(format: value < 0.1 ? "%.2fW" : "%.1fW", value)
}

func rate(_ value: Double?) -> String {
    guard let value else { return "–" }
    let units = ["B/s", "KB/s", "MB/s", "GB/s", "TB/s"]
    var index = 0, amount = value
    while amount >= 999.5 && index < units.count-1 {
        amount /= 1000
        index += 1
    }
    return String(format: index > 0 && amount < 9.95 ? "%.1f" : "%.0f", amount) + " " + units[index]
}

struct Display {
    var data = Snapshot()
    var cpu = [Double?]()
    var gpu = [Double?]()
    var groups = Group.allCases
    var width: CGFloat { groups.reduce(0) { $0 + $1.width } }

    mutating func update(_ value: Snapshot) {
        data = value
        cpu = Array(cpu.suffix(34)) + [value.cpuPercent]
        gpu = Array(gpu.suffix(34)) + [value.gpuPercent]
    }

    var description: String {
        func chip(_ load: Double?, _ temp: Double?, _ power: Double?) -> String {
            let percent = load.map { String(format: "%.1f%%", $0) } ?? "–"
            let degrees = temp.map { String(format: "%.1f°C", $0) } ?? "–"
            return "\(percent)  \(degrees)  \(watts(power))"
        }
        return [
            "CPU   " + chip(data.cpuPercent,data.cpuCelsius,data.cpuWatts),
            "GPU   " + chip(data.gpuPercent,data.gpuCelsius,data.gpuWatts),
            "内存压力  \(data.memoryPressure ?? "–")    整机  \(watts(data.systemWatts))",
            "热状态  \(data.thermalState.rawValue)",
            "磁盘    读 \(rate(data.diskReadBytesPerSecond))   写 \(rate(data.diskWriteBytesPerSecond))",
            "网络 \(data.networkInterface ?? "")    ↑ \(rate(data.uploadBytesPerSecond))   ↓ \(rate(data.downloadBytesPerSecond))"
        ].joined(separator:"\n")
    }

    @MainActor func image(dark: Bool, background: NSColor? = nil) -> NSImage {
        let size = NSSize(width:width,height:22)
        let image = NSImage(size:size)
        image.lockFocus()
        defer { image.unlockFocus() }
        if let background { background.setFill(); NSRect(origin:.zero,size:size).fill() }
        let fg = dark ? NSColor.white : NSColor(white:0.08,alpha:1)
        let blue = dark ? rgb(0x65cdff) : rgb(0x005ba6)
        let purple = dark ? rgb(0xc5abff) : rgb(0x6529aa)
        let orange = dark ? rgb(0xffb47b) : rgb(0xa03c00)
        let red = dark ? rgb(0xff6961) : rgb(0xb41524)
        let tempColor: NSColor = switch data.thermalState {
        case .nominal: fg
        case .fair: dark ? rgb(0xffdb54) : rgb(0x896500)
        case .serious: orange
        case .critical: red
        case .unknown: .gray
        }
        func label(_ s: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat,
                   _ color: NSColor, size: CGFloat = 9.5, bold: Bool = false, left: Bool = false) {
            var fontSize = size
            let text = s as NSString
            while true {
                let font = NSFont.monospacedDigitSystemFont(ofSize:fontSize, weight:bold ? .bold : .medium)
                let attrs: [NSAttributedString.Key: Any] = [.font:font,.foregroundColor:color]
                let d = text.size(withAttributes:attrs)
                if d.width <= w || fontSize <= 7 {
                    text.draw(at:NSPoint(x:left ? x : x+w-d.width,y:y-d.height/2),withAttributes:attrs)
                    break
                }
                fontSize -= 0.25
            }
        }
        var x: CGFloat = 0
        for group in groups {
            if x > 0 {
                fg.withAlphaComponent(0.24).setFill()
                NSRect(x:x-3,y:3,width:0.5,height:16).fill()
            }
            switch group {
            case .cpu, .gpu:
                let isCPU = group == .cpu
                let accent = isCPU ? blue : purple
                let degrees = isCPU ? data.cpuCelsius : data.gpuCelsius
                let percent = isCPU ? data.cpuPercent : data.gpuPercent
                label(group.name,x+2,16.5,20,accent,size:9,bold:true,left:true)
                label(degrees.map { String(format:"%.0f°",$0) } ?? "–",x+23,16.5,26,tempColor)
                label(watts(isCPU ? data.cpuWatts : data.gpuWatts),x+51,16.5,35,fg)
                chart(isCPU ? cpu : gpu, x:x+2,color:accent)
                label(percent.map { String(format:"%.0f%%",$0) } ?? "–",x+57,6,30,fg,size:10,bold:true)
            case .system:
                let dot: NSColor = switch data.memoryPressure {
                case "normal": dark ? rgb(0x55e58e) : rgb(0x098444)
                case "warning": orange
                case "critical": red
                default: .gray
                }
                dot.setFill()
                NSBezierPath(ovalIn:NSRect(x:x+4,y:13,width:6.5,height:6.5)).fill()
                label("RAM",x+14,16.5,26,fg,size:8.5,bold:true,left:true)
                label("ϟ",x+2,6,8,fg,size:10,bold:true,left:true)
                label(watts(data.systemWatts),x+10,6,32,fg,size:9,bold:true)
            case .disk, .network:
                let disk = group == .disk
                label(disk ? "R" : "↑",x+2,16.5,10,disk ? blue : orange,size:disk ? 9 : 10,bold:true,left:true)
                label(disk ? "W" : "↓",x+1,6,10,disk ? orange : blue,size:disk ? 9 : 10,bold:true,left:true)
                let width = group.width - (disk ? 18 : 14)
                label(rate(disk ? data.diskReadBytesPerSecond : data.uploadBytesPerSecond),x+12,16.5,width,fg)
                label(rate(disk ? data.diskWriteBytesPerSecond : data.downloadBytesPerSecond),x+12,6,width,fg)
            }
            x += group.width
        }
        return image
    }

    private func rgb(_ n: Int) -> NSColor {
        NSColor(srgbRed:CGFloat(n>>16)/255,green:CGFloat(n>>8 & 255)/255,blue:CGFloat(n & 255)/255,alpha:1)
    }

    @MainActor private func chart(_ values: [Double?], x: CGFloat, color: NSColor) {
        let bottom: CGFloat = 1.25
        let path = NSBezierPath()
        var start: CGFloat?
        var end = x
        func finish() {
            guard let start else { return }
            path.lineWidth = 0.85
            path.lineJoinStyle = .round
            color.setStroke()
            path.stroke()
            path.line(to:NSPoint(x:end,y:bottom))
            path.line(to:NSPoint(x:start,y:bottom))
            path.close()
            color.withAlphaComponent(0.26).setFill()
            path.fill()
            path.removeAllPoints()
        }
        color.withAlphaComponent(0.3).setFill()
        NSRect(x:x,y:1,width:54,height:0.5).fill()
        for (i,value) in values.enumerated() {
            guard let value else { finish(); start = nil; continue }
            end = x + 54 * CGFloat(35-values.count+i)/34
            let point = NSPoint(x:end,y:bottom + 9.5*value/100)
            if start == nil { start = end; path.move(to:point) } else { path.line(to:point) }
        }
        finish()
    }
}
