import AppKit
import SwiftUI
import ScreenCaptureKit
import ApplicationServices

struct DisplayOption: Identifiable {
    let id: CGDirectDisplayID
    let name: String
    let bounds: CGRect
}

struct TargetOption: Identifiable {
    let id: pid_t
    let name: String
}

@MainActor
final class AppModel: ObservableObject {
    @Published var screenPermission = false
    @Published var inputPermission = false
    @Published var displays: [DisplayOption] = []
    @Published var displayID: CGDirectDisplayID = CGMainDisplayID()
    @Published var targets: [TargetOption] = []
    @Published private(set) var foregroundName = "—"
    private var foregroundObservation: NSObjectProtocol?
    @Published var targetPID: pid_t = 0
    @Published var image: CGImage?
    @Published var capturing = false
    @Published var captureBusy = false
    @Published var actionBusy = false
    @Published var actionOutcome = "idle"
    @Published var controlEnabled = false
    @Published var x = "100"
    @Published var y = "100"
    @Published var text = ""
    @Published var key: KeyAction = .enter
    @Published var mouse: MouseAction = .click
    @Published var status = "Pronta. Abilita i permessi per iniziare."
    @Published var logs: [String] = []
    @Published var frameCount = 0
    private let engine = CaptureEngine()
    private var actionTask: Task<Void, Never>?
    private var permissionTimer: Timer?
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var stopped = false
    private var actionGeneration = UUID()
    var bounds: CGRect { displays.first(where: { $0.id == displayID })?.bounds ?? CGDisplayBounds(displayID) }
    var selectedPoint: CGPoint? {
        guard let px = Double(x), let py = Double(y), px.isFinite, py.isFinite else { return nil }
        return CGPoint(x: px, y: py)
    }

    init() {
        refreshPermissions(); refreshDisplays(); refreshTargets()
        if !CommandLine.arguments.contains("--mcp") {
            foregroundName = Foreground.current()?.name ?? "—"
            foregroundObservation = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.foregroundName = Foreground.current()?.name ?? "—" }
            }
        }
        engine.onFrame = { [weak self] image in
            guard let self else { return }
            self.image = image; self.frameCount += 1
            if self.frameCount == 1 { self.record("Acquisizione attiva: primo fotogramma ricevuto.") }
        }
        engine.onError = { [weak self] error in
            self?.capturing = false
            self?.record("Acquisizione interrotta: \(error.localizedDescription)")
        }
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshPermissions() }
        }
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { Task { @MainActor in self?.emergencyStop() } }
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { self?.emergencyStop() }
            return event
        }
    }

    func takeSnapshot() {
        record("Snapshot richiesto.")
        guard !captureBusy else { record("Un’acquisizione è già in corso."); return }
        refreshPermissions(); refreshDisplays()
        guard screenPermission else { record("Abilita Registrazione schermo prima di acquisire."); return }
        captureBusy = true
        let selectedID = displayID
        Task {
            let snapshotEngine = CaptureEngine()
            defer { captureBusy = false }
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                guard let display = content.displays.first(where: { $0.displayID == selectedID }) else {
                    record("Schermo non disponibile."); return
                }
                var frame: CGImage?
                snapshotEngine.onFrame = { frame = $0 }
                try await snapshotEngine.start(display: display, content: content)
                let deadline = Date().addingTimeInterval(8)
                while frame == nil && Date() < deadline {
                    try await Task.sleep(nanoseconds: 50_000_000)
                }
                try await snapshotEngine.stop()
                guard let frame, let data = NSBitmapImageRep(cgImage: frame).representation(using: .png, properties: [:]) else {
                    record("Snapshot non riuscito: nessun fotogramma ricevuto."); return
                }
                image = frame
                try await ChatSnapshotDestination.attachPNG(data)
                record("Snapshot allegato al messaggio di ChatGPT. Premi Invio per inviarlo.")
            } catch {
                try? await snapshotEngine.stop()
                record("Snapshot non riuscito: \(error.localizedDescription)")
            }
        }
    }

    func refreshPermissions() {
        screenPermission = CGPreflightScreenCaptureAccess()
        inputPermission = AXIsProcessTrusted() && CGPreflightPostEventAccess()
        if !inputPermission && controlEnabled { emergencyStop() }
    }

    func requestScreenPermission() {
        _ = CGRequestScreenCaptureAccess()
        refreshPermissions()
        if !screenPermission { openSettings("Privacy_ScreenCapture") }
        record("Autorizza Jarvisa Control in Registrazione schermo. Se macOS lo richiede, chiudi e riapri l’app.")
    }

    func requestInputPermission() {
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        openSettings("Privacy_Accessibility")
        refreshPermissions()
        record("Autorizza Jarvisa Control in Accessibilità.")
    }

    func openSettings(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") { NSWorkspace.shared.open(url) }
    }

    func refreshDisplays() {
        var ids = [CGDirectDisplayID](repeating: 0, count: 32)
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(32, &ids, &count) == .success else { return }
        displays = ids.prefix(Int(count)).enumerated().map { index, id in
            let rect = CGDisplayBounds(id)
            return DisplayOption(id: id, name: "Schermo \(index + 1) · \(Int(rect.width)) × \(Int(rect.height))", bounds: rect)
        }
        if !displays.contains(where: { $0.id == displayID }) { displayID = displays.first?.id ?? CGMainDisplayID() }
    }

    func refreshTargets() {
        targets = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && !$0.isTerminated && $0.processIdentifier != getpid()
                && $0.bundleIdentifier != Bundle.main.bundleIdentifier
        }.map { TargetOption(id: $0.processIdentifier, name: $0.localizedName ?? "App") }.sorted { $0.name < $1.name }
        if !targets.contains(where: { $0.id == targetPID }) {
            // Never silently retarget a click or keystroke to the first app in the list.
            if targetPID == 0, let front = Foreground.current(), targets.contains(where: { $0.id == front.pid }) {
                targetPID = front.pid
            } else {
                targetPID = 0
            }
        }
    }

    func toggleCapture() {
        guard !captureBusy else { return }
        captureBusy = true
        Task {
            defer { captureBusy = false }
            if capturing {
                do { try await engine.stop(); capturing = false; record("Acquisizione fermata.") }
                catch { capturing = false; record(error.localizedDescription) }
            } else {
                refreshPermissions(); refreshDisplays()
                guard screenPermission else { record("Abilita Registrazione schermo prima di acquisire."); return }
                let selectedID = displayID
                do {
                    let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                    guard let display = content.displays.first(where: { $0.displayID == selectedID }) else {
                        record("Schermo non disponibile. Aggiorna l’elenco."); return
                    }
                    frameCount = 0; image = nil
                    try await engine.start(display: display, content: content)
                    capturing = true
                    record("Acquisizione avviata.")
                } catch { record("Acquisizione non riuscita: \(error.localizedDescription)") }
            }
        }
    }

    func saveSnapshot() {
        guard let image else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "Jarvisa-\(Int(Date().timeIntervalSince1970)).png"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
            guard let data else { record("Impossibile creare il PNG."); return }
            try data.write(to: url, options: .atomic)
            record("PNG salvato: \(url.lastPathComponent)")
        } catch { record(error.localizedDescription) }
    }

    func selectPoint(_ point: CGPoint) { x = String(Int(point.x)); y = String(Int(point.y)) }

    // A move does not raise an application or enter the click/keyboard scheduler.
    // The automatic target applies only to .move. The GUI's action picker is
    // deliberately not consulted when constructing this single event.
    @discardableResult
    func moveImmediately(point: CGPoint, expectedBundle: String?) throws -> Foreground {
        try Task.checkCancellation()
        guard controlEnabled, !actionBusy, AXIsProcessTrusted(), CGPreflightPostEventAccess()
        else { throw ControlError.permissionRequired }
        let app = try Foreground.resolveMove(expected: expectedBundle)
        let id = displayID
        guard CGDisplayIsActive(id) != 0, CGDisplayBounds(id) == bounds else {throw ControlError.invalidPoint}
        let global = try ControlCore.globalPoint(local:point,displayBounds:bounds)
        let events = try ControlCore.mouseEvents(.move,at:global)
        guard events.count == 1, let event = events.first, event.type == .mouseMoved
        else { throw ControlError.eventUnavailable }
        try Foreground.noDrag()
        try Task.checkCancellation()
        _ = try Foreground.resolveMove(expected:app.bundle,pid:app.pid)
        event.post(tap:.cghidEventTap)
        actionOutcome = "sent"
        stopped = false
        record("Spostamento inviato.")
        return app
    }

    func runMouse() {
        do {
            guard let point = selectedPoint else { throw ControlError.invalidPoint }
            if mouse == .move {
                try moveImmediately(point: point, expectedBundle: nil)
                return
            }
            let id = displayID, frame = bounds
            let global = try ControlCore.globalPoint(local: point, displayBounds: frame)
            let events = try ControlCore.mouseEvents(mouse, at: global)
            schedule(label: "\(mouse.rawValue) a \(x), \(y)") { pid in
                guard CGDisplayIsActive(id) != 0, CGDisplayBounds(id) == frame else { throw ControlError.invalidPoint }
                try Foreground.noDrag()
                try Foreground.checkPoint(global,pid:pid)
                guard Foreground.current()?.pid == pid else {throw ControlError.targetUnavailable}
                // Down/up pairs are posted together, so cancellation never leaves a button pressed.
                for event in events { event.post(tap: .cghidEventTap) }
            }
        } catch { record(error.localizedDescription) }
    }

    func runKey() {
        do {
            let events = try ControlCore.keyEvents(key)
            schedule(label: "Tasto \(key.rawValue)") { _ in
                for event in events { event.post(tap: .cghidEventTap) }
            }
        } catch { record(error.localizedDescription) }
    }

    func runText() {
        let value = text
        guard !value.isEmpty else { return }
        schedule(label: "Scrittura di \(value.count) caratteri") { pid in
            guard let window = Foreground.focusedWindow(pid) else { throw ControlError.targetUnavailable }
            for character in value {
                try Task.checkCancellation()
                guard AXIsProcessTrusted(), CGPreflightPostEventAccess() else { throw ControlError.permissionRequired }
                guard Foreground.current()?.pid == pid, let active = Foreground.focusedWindow(pid),
                      CFEqual(active,window) else { throw ControlError.targetUnavailable }
                for event in try ControlCore.textEvents(character) { event.post(tap: .cghidEventTap) }
                await Task.yield()
            }
        }
    }

    private(set) var stopGeneration = UUID()

    // A verified, single-use accessibility target never activates a background app.
    func runVerifiedButton(_ button: VerifiedButtons.Button) {
        targetPID = button.pid
        schedule(label: "Pulsante verificato", verified: true) { _ in
            // consume() already checked this ticket. Recheck after queued STOPs.
            try Task.checkCancellation()
            guard self.controlEnabled else { throw ControlError.permissionRequired }
            try VerifiedButtons.verify(button)
            try Task.checkCancellation()
            try VerifiedButtons.press(button)
        }
    }

    func waitForAction() async throws {
        guard let task = actionTask else { throw ControlError.targetUnavailable }
        await task.value
        try Task.checkCancellation()
    }

    private func schedule(label: String, verified: Bool = false,
                          operation: @escaping @MainActor (pid_t) async throws -> Void) {
        refreshPermissions()
        guard controlEnabled, inputPermission, !actionBusy else { record("Abilita il controllo e Accessibilità."); return }
        let pid = targetPID
        guard pid != 0, let target = NSRunningApplication(processIdentifier: pid), !target.isTerminated else {
            record(ControlError.targetUnavailable.localizedDescription); return
        }
        let initialPID = Foreground.current()?.pid
        let initialWindow = initialPID == pid && !verified ? Foreground.focusedWindow(pid) : nil
        actionBusy = true; stopped = false
        actionOutcome = "pending"
        let generation = UUID(); actionGeneration = generation
        actionTask = Task {
            defer {
                if actionGeneration == generation { actionBusy = false; actionTask = nil }
            }
            do {
                try Task.checkCancellation()
                guard controlEnabled, AXIsProcessTrusted(), CGPreflightPostEventAccess() else { throw ControlError.permissionRequired }
                guard !target.isTerminated else { throw ControlError.targetUnavailable }
                if Foreground.current()?.pid != pid {
                    guard !verified, initialPID != pid, Foreground.current()?.pid == initialPID,
                          target.activate(options: [.activateIgnoringOtherApps]) else { throw ControlError.targetUnavailable }
                    if NSApp.isActive { NSApp.hide(nil) }
                    // Only wait while macOS is actually changing focus. Do not retry
                    // activation or steal focus back after a third app takes over.
                    let deadline = ProcessInfo.processInfo.systemUptime + 0.6
                    while Foreground.current()?.pid != pid {
                        let observed = Foreground.current()?.pid
                        guard (observed == nil || observed == initialPID || observed == pid),
                              !target.isTerminated, ProcessInfo.processInfo.systemUptime < deadline
                        else { throw ControlError.targetUnavailable }
                        if observed == pid { break }
                        try await Task.sleep(nanoseconds: 5_000_000)
                    }
                }
                try Task.checkCancellation()
                guard actionGeneration == generation, controlEnabled, AXIsProcessTrusted(),
                      CGPreflightPostEventAccess(), !target.isTerminated,
                      Foreground.current()?.pid == pid else { throw ControlError.targetUnavailable }
                if let original = initialWindow {
                    guard let current = Foreground.focusedWindow(pid), CFEqual(original,current)
                    else { throw ControlError.targetUnavailable }
                }
                try await operation(pid)
                guard actionGeneration == generation else {return}
                actionOutcome = "sent"
                record("Eventi inviati: \(label).")
            } catch is CancellationError { /* STOP records the outcome */ }
            catch {
                guard actionGeneration == generation else {return}
                actionOutcome = "failed"; record(error.localizedDescription)
            }
        }
    }

    static let stopMessage = Notification.Name("it.krizar.jarvisa-control.stop.v1")
    func stopAllSessions() {
        emergencyStop()
        DistributedNotificationCenter.default().postNotificationName(Self.stopMessage,
            object: nil, userInfo: nil, deliverImmediately: true)
    }

    func emergencyStop() {
        stopGeneration = UUID()
        if actionBusy { actionOutcome = "cancelled" }
        actionTask?.cancel(); actionTask = nil
        actionGeneration = UUID(); actionBusy = false; controlEnabled = false
        guard !stopped else { return }
        stopped = true
        record("STOP · controllo disattivato.")
    }

    func record(_ message: String) {
        status = message
        if !CommandLine.arguments.contains("--mcp") {
            let directory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/JarvisaControl", isDirectory: true)
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let entry = "\(Date().ISO8601Format()) \(message)\n"
            let url = directory.appendingPathComponent("snapshot-status.log")
            if let data = entry.data(using: .utf8) {
                if !FileManager.default.fileExists(atPath: url.path) { FileManager.default.createFile(atPath: url.path, contents: nil) }
                if let handle = try? FileHandle(forWritingTo: url) {
                    defer { try? handle.close() }
                    _ = try? handle.seekToEnd()
                    try? handle.write(contentsOf: data)
                }
            }
        }
        logs.insert("\(Date().formatted(date: .omitted, time: .standard))  \(message)", at: 0)
        if logs.count > 60 { logs.removeLast(logs.count - 60) }
    }
}
