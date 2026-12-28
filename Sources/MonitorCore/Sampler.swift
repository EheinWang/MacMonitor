import Foundation
import Hardware
import SystemConfiguration

public struct Snapshot: Encodable, Sendable {
    public var thermalState: ThermalLevel = .unknown
    public var memoryPressure: String?
    public var cpuPercent, gpuPercent, cpuWatts, gpuWatts, systemWatts: Double?
    public var cpuPowerSource, gpuPowerSource: String?
    public var cpuCelsius, gpuCelsius: Double?
    public var diskReadBytesPerSecond, diskWriteBytesPerSecond: Double?
    public var networkInterface: String?
    public var uploadBytesPerSecond, downloadBytesPerSecond: Double?

    public init() {}
}

struct Ticks {
    let user, system, idle, nice: UInt32

    static func read() -> Ticks? {
        let port = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, port) }
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: info)/MemoryLayout<integer_t>.size)
        let capacity = Int(count)
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: capacity) {
                host_statistics(port, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard status == KERN_SUCCESS else { return nil }
        let t = info.cpu_ticks
        return Ticks(user: t.0, system: t.1, idle: t.2, nice: t.3)
    }

    func usage(since previous: Ticks) -> Double? {
        let busy = Double(user &- previous.user) + Double(system &- previous.system) + Double(nice &- previous.nice)
        let total = busy + Double(idle &- previous.idle)
        return total > 0 ? 100 * busy / total : nil
    }
}

struct Traffic {
    let name: String
    let received, sent, time: UInt64

    static func read() -> Traffic? {
        // Prefer the physical primary route. When a tunnel takes over, select
        // one active hardware service instead of counting its traffic twice.
        var names = [String]()
        for family in ["IPv4", "IPv6"] {
            let key = "State:/Network/Global/\(family)" as CFString
            if let info = SCDynamicStoreCopyValue(nil, key) as? [String:Any],
               let name = info["PrimaryInterface"] as? String, name.hasPrefix("en") {
                names.append(name)
            }
        }
        if names.isEmpty {
            let pattern = "State:/Network/Service/[^/]+/IPv[46]" as CFString
            let services = SCDynamicStoreCopyMultiple(nil, nil, [pattern] as CFArray) as? [String:Any]
            for key in (services?.keys.sorted() ?? []) {
                if let item = services?[key] as? [String:Any], item["Router"] != nil,
                   let name = item["InterfaceName"] as? String, name.hasPrefix("en") {
                    names.append(name)
                }
            }
        }
        for name in names {
            var received: UInt64 = 0, sent: UInt64 = 0
            if interfaceBytes(if_nametoindex(name), &received, &sent) {
                return Traffic(name: name, received: received, sent: sent, time: DispatchTime.now().uptimeNanoseconds)
            }
        }
        return nil
    }

    func rates(since old: Traffic) -> (up: Double, down: Double)? {
        guard old.name == name, time > old.time, received >= old.received, sent >= old.sent else { return nil }
        let dt = Double(time - old.time) / 1e9
        return (Double(sent-old.sent)/dt, Double(received-old.received)/dt)
    }
}

public func memoryPressure() -> String? {
    var value: Int32 = 0
    var count = MemoryLayout.size(ofValue: value)
    guard sysctlbyname("kern.memorystatus_vm_pressure_level", &value, &count, nil, 0) == 0 else { return nil }
    return [1:"normal", 2:"warning", 4:"critical"][value]
}

private final class Sensors {
    let handle = hardwareOpen()
    deinit { hardwareClose(handle) }
}

public actor Sampler {
    private var hardware: Sensors?
    private var disk = DiskMonitor()
    private var cpu: Ticks?
    private var traffic: Traffic?

    public init() {}

    public func reset() {
        hardware = nil
        disk = DiskMonitor()
        cpu = nil
        traffic = nil
    }

    public func sample() -> Snapshot {
        autoreleasepool {
            if hardware == nil { hardware = Sensors() }
            var result = Snapshot()
            let h = hardwareRead(hardware?.handle)
            result.thermalState = ThermalLevel(ProcessInfo.processInfo.thermalState)
            result.memoryPressure = memoryPressure()
            result.gpuPercent = h.gpuPercent.isFinite ? h.gpuPercent : nil
            result.cpuCelsius = h.cpuTemp.isFinite ? h.cpuTemp : nil
            result.gpuCelsius = h.gpuTemp.isFinite ? h.gpuTemp : nil
            result.systemWatts = h.systemWatts.isFinite ? h.systemWatts : nil
            if h.cpuWatts.isFinite {
                result.cpuWatts = h.cpuWatts
                result.cpuPowerSource = h.cpuCLPC ? "CLPC" : "Energy Model"
            }
            if h.gpuWatts.isFinite {
                result.gpuWatts = h.gpuWatts
                result.gpuPowerSource = h.gpuCLPC ? "CLPC" : "Energy Model"
            }
            let ticks = Ticks.read()
            if let cpu { result.cpuPercent = ticks?.usage(since: cpu) }
            cpu = ticks
            let current = Traffic.read()
            result.networkInterface = current?.name
            if let traffic, let rates = current?.rates(since: traffic) {
                result.uploadBytesPerSecond = rates.up
                result.downloadBytesPerSecond = rates.down
            }
            traffic = current
            let rates = disk.sample()
            result.diskReadBytesPerSecond = rates?.readBytesPerSecond
            result.diskWriteBytesPerSecond = rates?.writeBytesPerSecond
            return result
        }
    }
}
