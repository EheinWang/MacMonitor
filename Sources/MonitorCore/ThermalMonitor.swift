import Foundation

public enum ThermalLevel: String, Codable, Sendable {
    case nominal, fair, serious, critical, unknown

    public init(_ state: ProcessInfo.ThermalState) {
        switch state {
        case .nominal: self = .nominal
        case .fair: self = .fair
        case .serious: self = .serious
        case .critical: self = .critical
        @unknown default: self = .unknown
        }
    }
}

/// Emits the current system-wide level once, then only on changes.
@MainActor
public final class ThermalMonitor: NSObject {
    private let center: NotificationCenter
    private let read: @MainActor () -> ThermalLevel
    private var receive: (@MainActor (ThermalLevel) -> Void)?
    private var last: ThermalLevel?

    public override convenience init() {
        self.init(center: .default) { ThermalLevel(ProcessInfo.processInfo.thermalState) }
    }

    init(center: NotificationCenter, read: @escaping @MainActor () -> ThermalLevel) {
        self.center = center
        self.read = read
        super.init()
    }

    public func start(_ receive: @escaping @MainActor (ThermalLevel) -> Void) {
        stop()
        self.receive = receive
        // Foundation requires a read before registering. Recheck after registration
        // so a transition during setup cannot leave the initial value stale.
        _ = read()
        center.addObserver(self, selector: #selector(changed(_:)),
                           name: ProcessInfo.thermalStateDidChangeNotification, object: nil)
        refresh()
    }

    public func stop() {
        center.removeObserver(self, name: ProcessInfo.thermalStateDidChangeNotification, object: nil)
        receive = nil
        last = nil
    }

    @objc private nonisolated func changed(_ notification: Notification) {
        Task { @MainActor [weak self] in self?.refresh() }
    }

    private func refresh() {
        guard let receive else { return }
        let level = read()
        guard last != level else { return }
        last = level
        receive(level)
    }
}
