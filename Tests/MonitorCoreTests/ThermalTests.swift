import Foundation
import Testing
@testable import MonitorCore

@Test func levels() {
    #expect(ThermalLevel(.nominal) == .nominal)
    #expect(ThermalLevel(.fair) == .fair)
    #expect(ThermalLevel(.serious) == .serious)
    #expect(ThermalLevel(.critical) == .critical)
}

@MainActor private final class Fixture {
    var level = ThermalLevel.nominal
    var samples: [ThermalLevel] = []
}

@Test @MainActor func transitions() async {
    let center = NotificationCenter()
    let fixture = Fixture()
    let monitor = ThermalMonitor(center: center) { fixture.level }
    monitor.start { fixture.samples.append($0) }
    #expect(fixture.samples == [.nominal])
    let name = ProcessInfo.thermalStateDidChangeNotification
    fixture.level = .serious
    await Task.detached { center.post(name: name, object: nil) }.value
    center.post(name: name, object: nil)
    await Task { @MainActor in }.value
    #expect(fixture.samples == [.nominal, .serious])
    monitor.stop()
    fixture.level = .fair
    center.post(name: name, object: nil)
    await Task { @MainActor in }.value
    #expect(fixture.samples == [.nominal, .serious])
    monitor.start { fixture.samples.append($0) }
    #expect(fixture.samples == [.nominal, .serious, .fair])
    monitor.stop()
}
