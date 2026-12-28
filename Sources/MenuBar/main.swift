import AppKit
import MonitorCore

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let sampler = Sampler()
    private let thermal = ThermalMonitor()
    private let pressure = DispatchSource.makeMemoryPressureSource(eventMask:[.normal,.warning,.critical],queue:.main)
    private var status: NSStatusItem!
    private var display = Display()
    private var loop: Task<Void,Never>?
    private let menu = NSMenu()
    private var panel: NSPanel?
    private var compact = false
    private var fitTask: Task<Void,Never>?
    private var openedForSpace = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let visible = UserDefaults.standard.stringArray(forKey:"visibleGroups") {
            let selected = Group.allCases.filter { visible.contains($0.rawValue) }
            if !selected.isEmpty { display.groups = selected }
        }
        menu.delegate = self
        placeStatusItem()
        NotificationCenter.default.addObserver(self,selector:#selector(retryIfCompact),
            name:NSApplication.didChangeScreenParametersNotification,object:nil)
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(statsTerminated(_:)),
            name:NSWorkspace.didTerminateApplicationNotification,object:nil)
        thermal.start { [weak self] state in
            self?.display.data.thermalState = state
            self?.render()
        }
        pressure.setEventHandler { [weak self] in
            self?.display.data.memoryPressure = memoryPressure()
            self?.render()
        }
        pressure.resume()
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(restart),
            name:NSWorkspace.didWakeNotification,object:nil)
        restart()
    }

    @objc private func statsTerminated(_ event: Notification) {
        if let app = event.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
           app.bundleIdentifier == "eu.exelban.Stats" {
            // Give the menu bar agent time to release the previous item's slot.
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(1))
                self?.retryIfCompact()
            }
        }
    }

    @objc private func retryIfCompact() {
        if compact { placeStatusItem() }
    }

    // Recreate the item when growing it. Resizing an offscreen status window
    // in place can leave it at a stale position under the camera housing.
    @objc private func placeStatusItem() {
        fitTask?.cancel()
        if let status {
            status.menu = nil
            NSStatusBar.system.removeStatusItem(status)
        }
        compact = false
        status = NSStatusBar.system.statusItem(withLength:display.width)
        status.menu = menu
        render()
        fitTask = Task { [weak self] in
            try? await Task.sleep(for:.milliseconds(950))
            guard !Task.isCancelled, let self, let window = status.button?.window else { return }
            let fits = window.screen.map {
                fitsMenuBar(window.frame, screen: $0.frame, left: $0.auxiliaryTopLeftArea,
                            right: $0.auxiliaryTopRightArea)
            } ?? false
            if CommandLine.arguments.contains("--diagnose-placement") {
                let line = "frame=\(window.frame) visible=\(window.occlusionState.contains(.visible)) fits=\(fits)\n"
                FileHandle.standardOutput.write(Data(line.utf8))
            }
            if fits {
                if openedForSpace { panel?.orderOut(nil); openedForSpace = false }
                return
            }
            compact = true
            status.length = 24
            render()
            if !openedForSpace {
                openedForSpace = true
                showPreview()
            }
        }
    }

    @objc private func restart() {
        loop?.cancel()
        display.cpu.removeAll()
        display.gpu.removeAll()
        loop = Task {
            await sampler.reset()
            while !Task.isCancelled {
                let sample = await sampler.sample()
                guard !Task.isCancelled else { return }
                display.update(sample)
                render()
                try? await Task.sleep(for:.seconds(1),tolerance:.milliseconds(50))
            }
        }
    }

    private func render() {
        guard let button = status.button else { return }
        let dark = button.effectiveAppearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua
        if compact {
            button.image = NSImage(systemSymbolName:"waveform.path.ecg",accessibilityDescription:"MacMonitor")
        } else {
            button.image = display.image(dark:dark)
        }
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleNone
        button.toolTip = display.description
        button.setAccessibilityLabel("MacMonitor")
        button.setAccessibilityValue(display.description)
        if let panel, panel.isVisible {
            var full = display
            full.groups = Group.allCases
            (panel.contentView as? NSImageView)?.image = full.image(dark:true)
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        for line in display.description.split(separator:"\n") {
            menu.addItem(withTitle:String(line),action:nil,keyEquivalent:"")
        }
        menu.addItem(.separator())
        if compact {
            menu.addItem(withTitle:"空间不足，已显示为图标",action:nil,keyEquivalent:"")
            menu.addItem(withTitle:"重新尝试展开",action:#selector(placeStatusItem),keyEquivalent:"").target = self
            menu.addItem(.separator())
        }
        for group in Group.allCases {
            let item = menu.addItem(withTitle:group.name,action:#selector(toggle(_:)),keyEquivalent:"")
            item.target = self
            item.representedObject = group.rawValue
            item.state = display.groups.contains(group) ? .on : .off
        }
        menu.addItem(.separator())
        menu.addItem(withTitle:"预览完整布局",action:#selector(showPreview),keyEquivalent:"").target = self
        menu.addItem(withTitle:"退出 MacMonitor",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
    }

    @objc private func toggle(_ item: NSMenuItem) {
        guard let raw = item.representedObject as? String, let group = Group(rawValue:raw) else { return }
        var selection = Set(display.groups)
        if selection.contains(group) {
            guard selection.count > 1 else { NSSound.beep(); return }
            selection.remove(group)
        } else { selection.insert(group) }
        display.groups = Group.allCases.filter { selection.contains($0) }
        UserDefaults.standard.set(display.groups.map(\.rawValue),forKey:"visibleGroups")
        placeStatusItem()
    }

    // Also reachable by reopening the running app if macOS hides the menu item behind the notch.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPreview()
        return true
    }

    @objc private func showPreview() {
        if panel == nil {
            let p = NSPanel(contentRect:NSRect(x:0,y:0,width:388,height:54),
                            styleMask:[.titled,.closable,.utilityWindow],backing:.buffered,defer:false)
            p.title = "MacMonitor"
            p.isReleasedWhenClosed = false
            p.hidesOnDeactivate = false
            p.backgroundColor = NSColor(srgbRed:0.09,green:0.14,blue:0.21,alpha:1)
            p.contentView = NSImageView(frame:p.contentView!.bounds)
            if let frame = NSScreen.main?.visibleFrame {
                p.setFrameTopLeftPoint(NSPoint(x:frame.maxX-p.frame.width-12,y:frame.maxY-12))
            } else { p.center() }
            panel = p
        }
        panel?.orderFrontRegardless()
        render()
    }

    func applicationWillTerminate(_ notification: Notification) {
        loop?.cancel()
        pressure.cancel()
        thermal.stop()
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
