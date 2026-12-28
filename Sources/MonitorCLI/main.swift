import Foundation
import MonitorCore

let args = Array(CommandLine.arguments.dropFirst())
guard args.isEmpty || args == ["--watch"] || args == ["--stream"] else {
    FileHandle.standardError.write(Data("Usage: mac-monitor [--watch | --stream]\n".utf8))
    exit(64)
}
if args == ["--watch"] {
    let monitor = ThermalMonitor()
    monitor.start { state in
        FileHandle.standardOutput.write(Data("{\"thermalState\":\"\(state.rawValue)\"}\n".utf8))
    }
    dispatchMain()
}
let sampler = Sampler()
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
_ = await sampler.sample()
repeat {
    try await Task.sleep(for: .seconds(1))
    let sample = await sampler.sample()
    FileHandle.standardOutput.write(try encoder.encode(sample) + Data([10]))
} while args == ["--stream"]
