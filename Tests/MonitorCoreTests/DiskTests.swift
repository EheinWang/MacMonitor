import Testing
@testable import MonitorCore

@Test func diskRates() {
    var sampler = DiskMonitor()
    let a = DiskBytes(read: 100, write: 100)
    let b = DiskBytes(read: 150, write: 125)
    #expect(sampler.update([1:a], nanoseconds: 0) == nil)
    #expect(sampler.update([1:b, 2:a], nanoseconds: 500_000_000) == DiskRates(readBytesPerSecond: 100, writeBytesPerSecond: 50))
    #expect(sampler.update([1:b, 2:b], nanoseconds: 2_500_000_000) == DiskRates(readBytesPerSecond: 25, writeBytesPerSecond: 12.5))
    #expect(sampler.update([1:a], nanoseconds: 3_000_000_000) == nil)
    #expect(sampler.update([1:a], nanoseconds: 4_000_000_000) == DiskRates(readBytesPerSecond: 0, writeBytesPerSecond: 0))
    #expect(sampler.update([:], nanoseconds: 5_000_000_000) == nil)
}
