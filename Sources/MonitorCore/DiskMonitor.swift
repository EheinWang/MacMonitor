import Foundation
import IOKit.storage

public struct DiskRates: Codable, Equatable, Sendable {
    public let readBytesPerSecond: Double
    public let writeBytesPerSecond: Double
}

struct DiskBytes {
    let read: UInt64
    let write: UInt64
}

/// One baseline per storage driver. A volume and its APFS siblings share a driver.
public struct DiskMonitor {
    private var previous: [UInt64: DiskBytes] = [:]
    private var time: UInt64 = 0
    public init() {}

    public mutating func sample() -> DiskRates? {
        let bytes = Self.counters()
        return update(bytes, nanoseconds: DispatchTime.now().uptimeNanoseconds)
    }

    mutating func update(_ current: [UInt64: DiskBytes], nanoseconds: UInt64) -> DiskRates? {
        defer { previous = current; time = nanoseconds }
        guard nanoseconds > time else { return nil }
        let elapsed = Double(nanoseconds - time) / 1e9
        var read = 0.0, write = 0.0, valid = false
        for (id, bytes) in current {
            guard let old = previous[id], bytes.read >= old.read, bytes.write >= old.write else { continue }
            read += Double(bytes.read - old.read)
            write += Double(bytes.write - old.write)
            valid = true
        }
        return valid ? DiskRates(readBytesPerSecond: read / elapsed, writeBytesPerSecond: write / elapsed) : nil
    }

    private static func counters() -> [UInt64: DiskBytes] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &iterator) == KERN_SUCCESS else { return [:] }
        defer { IOObjectRelease(iterator) }
        var result: [UInt64: DiskBytes] = [:]
        while true {
            let driver = IOIteratorNext(iterator)
            if driver == 0 { break }
            defer { IOObjectRelease(driver) }
            // Do not count a mounted DMG in addition to its backing store.
            let flags = IOOptionBits(kIORegistryIterateParents | kIORegistryIterateRecursively)
            let device = IORegistryEntrySearchCFProperty(driver, kIOServicePlane,
                kIOPropertyDeviceCharacteristicsKey as CFString, nil, flags) as? NSDictionary
            if device?[kIOPropertyProductNameKey] as? String == "Disk Image" { continue }
            var id: UInt64 = 0
            guard IORegistryEntryGetRegistryEntryID(driver, &id) == KERN_SUCCESS,
                  let stats = IORegistryEntryCreateCFProperty(driver, kIOBlockStorageDriverStatisticsKey as CFString, nil, 0)?.takeRetainedValue() as? NSDictionary,
                  let r = stats[kIOBlockStorageDriverStatisticsBytesReadKey] as? NSNumber,
                  let w = stats[kIOBlockStorageDriverStatisticsBytesWrittenKey] as? NSNumber else { continue }
            result[id] = DiskBytes(read: r.uint64Value, write: w.uint64Value)
        }
        return result
    }
}
