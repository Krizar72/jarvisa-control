import AppKit
import ApplicationServices

/// An observation, never an authorization. Re-read before posting input.
@MainActor
struct Foreground {
    let name: String
    let bundle: String
    let pid: pid_t
    let regular: Bool
    var description: [String:Any] {
        ["name": name, "bundle_id": bundle, "pid": pid, "regular": regular]
    }

    static func current() -> Foreground? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              !app.isTerminated, !app.isHidden, app.processIdentifier > 0,
              let id = app.bundleIdentifier, !id.isEmpty else { return nil }
        return Foreground(name: app.localizedName ?? id, bundle: id, pid: app.processIdentifier,
                          regular: app.activationPolicy == .regular)
    }

    static var payload: Any {
        if let app = current() { return app.description }
        return NSNull()
    }

    static func resolveMove(expected: String?, pid: pid_t? = nil) throws -> Foreground {
        guard let app = current(), app.regular,
              expected == nil || expected == app.bundle,
              pid == nil || pid == app.pid else { throw ControlError.targetUnavailable }
        return app
    }

    static func noDrag() throws {
        for button in [CGMouseButton.left, .right, .center] {
            guard !CGEventSource.buttonState(.combinedSessionState, button: button) else {
                throw ControlError.dragInProgress
            }
        }
    }

    static func checkPoint(_ point: CGPoint, pid: pid_t) throws {
        var hit: AXUIElement?, owner: pid_t = -1
        let system = AXUIElementCreateSystemWide()
        guard AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &hit) == .success,
              let hit, AXUIElementGetPid(hit, &owner) == .success, owner == pid else {
            throw ControlError.targetUnavailable
        }
    }

    static func focusedWindow(_ pid: pid_t) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        guard let win = VisibleButtonReader.value(app,kAXFocusedWindowAttribute),
              CFGetTypeID(win) == AXUIElementGetTypeID() else { return nil }
        return (win as! AXUIElement)
    }
}
