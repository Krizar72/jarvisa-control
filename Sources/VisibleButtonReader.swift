import AppKit
import ApplicationServices

// A short-lived reference to the actual AX element, never a stored click point.
// No text fields, document paths or background applications are inspected.
@MainActor
class VisibleButtonReader {
    struct Button {
        let pid: pid_t
        let bundle: String
        let window: AXUIElement
        let node: AXUIElement
        let label: String
        let rect: CGRect
        let display: CGDirectDisplayID
        let displayBounds: CGRect
        let enabled: Bool

        func sameTarget(as other: Button) -> Bool {
            pid == other.pid && bundle == other.bundle && label == other.label &&
                enabled && other.enabled && rect == other.rect &&
                display == other.display && displayBounds == other.displayBounds &&
                CFEqual(window, other.window) && CFEqual(node, other.node)
        }
    }

    static func error(_ reason: String) -> NSError {
        NSError(domain:"Jarvisa.VerifiedButtons",code:1,userInfo:[NSLocalizedDescriptionKey:reason])
    }
    static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
    static func value(_ el: AXUIElement,_ key: String) -> CFTypeRef? {
        var result: CFTypeRef?
        return AXUIElementCopyAttributeValue(el,key as CFString,&result) == .success ? result : nil
    }
    // Unsupported optional attributes are normal. A timeout is not evidence
    // of absence: excluding an unreadable peer could make a label look unique.
    static func optional<T>(_ el: AXUIElement, _ key: String) throws -> T? {
        var result: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(el, key as CFString, &result)
        if status == .attributeUnsupported || status == .noValue { return nil }
        guard status == .success, let typed = result as? T else {
            throw error("Lettura parziale. Ripeti l’ispezione prima di agire.")
        }
        return typed
    }
    static func bounds(_ node: AXUIElement) -> CGRect? {
        var p = CGPoint.zero
        var size = CGSize.zero
        guard let pos = value(node,kAXPositionAttribute), let dim = value(node,kAXSizeAttribute),
              CFGetTypeID(pos)==AXValueGetTypeID(),CFGetTypeID(dim)==AXValueGetTypeID(),
              AXValueGetValue(pos as! AXValue,.cgPoint,&p),
              AXValueGetValue(dim as! AXValue,.cgSize,&size),size.width > 0,size.height > 0 else {return nil}
        return CGRect(origin:p,size:size)
    }
    static func atCenter(_ item: Button) throws -> Bool {
        let system = AXUIElementCreateSystemWide()
        var live: AXUIElement?, owner:pid_t = -1
        guard AXUIElementCopyElementAtPosition(system,Float(item.rect.midX),Float(item.rect.midY),&live) == .success,
              let live, AXUIElementGetPid(live,&owner) == .success else {
            throw error("Punto centrale non verificabile. Nessuna pressione.")
        }
        guard owner == item.pid, CFEqual(live,item.node) else {return false}
        guard let window = value(live,kAXWindowAttribute) else {throw error("Finestra non disponibile.")}
        return CFEqual(window,item.window)
    }
    static func checkFocus(_ bundle:String, _ pid:pid_t? = nil) throws -> pid_t {
        guard AXIsProcessTrusted(), CGPreflightScreenCaptureAccess(),
              let app=NSWorkspace.shared.frontmostApplication, app.activationPolicy == .regular,
              app.bundleIdentifier == bundle, bundle != Bundle.main.bundleIdentifier,
              !app.isTerminated,!app.isHidden, pid == nil || pid == app.processIdentifier else {
            throw error("Serve l’app richiesta in primo piano e i permessi di lettura e controllo.")
        }
        return app.processIdentifier
    }
    // Fail on a partial traversal rather than treating an incomplete set as unique.
    static func scan(_ bundle:String, expectedPID:pid_t? = nil, allowDescriptions:Bool = false) throws -> [Button] {
        let pid = try checkFocus(bundle,expectedPID)
        let root = AXUIElementCreateApplication(pid)
        // The application timeout alone does not bound calls on child nodes.
        let system = AXUIElementCreateSystemWide()
        guard AXUIElementSetMessagingTimeout(system,0.08) == .success else {throw error("Finestra non disponibile.")}
        defer { AXUIElementSetMessagingTimeout(system,0) }
        let deadline = now + 0.35
        let partial = error("Lettura incompleta. Usa una nuova acquisizione dello schermo.")
        guard let windows=value(root,kAXWindowsAttribute) as? [AXUIElement],
              !windows.isEmpty, windows.count <= 20 else {throw partial}
        var ids=[CGDirectDisplayID](repeating:0,count:32), count:UInt32=0
        guard CGGetActiveDisplayList(32,&ids,&count) == .success else {throw partial}
        let displays=ids.prefix(Int(count)).map { ($0,CGDisplayBounds($0)) }
        var buttons=[Button]()
        var visited=0
        let keys=[kAXRoleAttribute,kAXChildrenAttribute] as CFArray
        for window in windows {
            let minimized: Bool? = try optional(window,kAXMinimizedAttribute)
            if minimized == true {continue}
            let modal: Bool? = try optional(window,kAXModalAttribute)
            let sheets: [AXUIElement]? = try optional(window,"AXSheets")
            let subrole: String? = try optional(window,kAXSubroleAttribute)
            guard now < deadline, modal != true, sheets?.isEmpty != false,
                  subrole != kAXDialogSubrole, subrole != kAXSystemDialogSubrole,
                  let frame=bounds(window) else {throw partial}
            guard displays.contains(where:{$0.1.intersects(frame)}) else {continue}
            var pending=[window]
            while let node=pending.popLast() {
                visited+=1
                guard visited<=700,now<deadline else {throw partial}
                var values:CFArray?
                guard AXUIElementCopyMultipleAttributeValues(node,keys,[],&values) == .success,
                      let pair=values as? [AnyObject],pair.count==2,let role=pair[0] as? String else {throw partial}
                if role==kAXSheetRole || role==kAXMenuRole {throw partial}
                if role != kAXButtonRole {
                    if let children=pair[1] as? [AXUIElement] {
                        guard visited+pending.count+children.count<=700 else {throw partial}
                        pending.append(contentsOf:children)
                    } else if CFGetTypeID(pair[1]) == AXValueGetTypeID() {
                        var e: AXError = .success
                        guard AXValueGetValue(pair[1] as! AXValue, .axError, &e),
                              e == .attributeUnsupported || e == .noValue else {throw partial}
                    } else {throw partial}
                    continue
                }
                var title: String? = try optional(node,kAXTitleAttribute)
                // AXDescription is the visual label on many SwiftUI buttons. It is
                // accepted only for local reading, never to issue a press ticket.
                if allowDescriptions && (title?.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty ?? true) {
                    let subrole: String? = try optional(node,kAXSubroleAttribute)
                    if let subrole, subrole != "AXUnknown" && !subrole.isEmpty {continue}
                    title = try optional(node,kAXDescriptionAttribute)
                }
                guard let name=title,!name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,
                      name.utf16.count<=128 else {continue}
                guard let rect=bounds(node), let enabled=value(node,kAXEnabledAttribute) as? Bool else {throw partial}
                guard frame.contains(rect), let display=displays.first(where:{$0.1.contains(rect)}) else {continue}
                let button=Button(pid:pid,bundle:bundle,window:window,node:node,label:name,rect:rect,
                                  display:display.0,displayBounds:display.1,enabled:enabled)
                if try atCenter(button) {buttons.append(button)}
            }
        }
        guard now<deadline,buttons.count<=64 else {throw partial}
        _ = try checkFocus(bundle,pid)
        return buttons
    }

}
