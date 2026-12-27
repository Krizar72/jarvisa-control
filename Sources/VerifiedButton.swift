import AppKit
import ApplicationServices

// A short-lived reference to the actual AX element, never a stored click point.
// No text fields, document paths or background applications are inspected.
@MainActor
final class VerifiedButtons {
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

    private struct Ticket {
        let button: Button
        let deadline: TimeInterval
    }

    private var tickets = [String:Ticket]()
    func invalidate() { tickets.removeAll() }

    private static func error(_ reason: String) -> NSError {
        NSError(domain:"Jarvisa.VerifiedButtons",code:1,userInfo:[NSLocalizedDescriptionKey:reason])
    }
    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
    private static func value(_ el: AXUIElement,_ key: String) -> CFTypeRef? {
        var result: CFTypeRef?
        return AXUIElementCopyAttributeValue(el,key as CFString,&result) == .success ? result : nil
    }
    // Unsupported optional attributes are normal. A timeout is not evidence
    // of absence: excluding an unreadable peer could make a label look unique.
    private static func optional<T>(_ el: AXUIElement, _ key: String) throws -> T? {
        var result: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(el, key as CFString, &result)
        if status == .attributeUnsupported || status == .noValue { return nil }
        guard status == .success, let typed = result as? T else {
            throw error("Lettura parziale. Ripeti l’ispezione prima di agire.")
        }
        return typed
    }
    private static func bounds(_ node: AXUIElement) -> CGRect? {
        var p = CGPoint.zero
        var size = CGSize.zero
        guard let pos = value(node,kAXPositionAttribute), let dim = value(node,kAXSizeAttribute),
              CFGetTypeID(pos)==AXValueGetTypeID(),CFGetTypeID(dim)==AXValueGetTypeID(),
              AXValueGetValue(pos as! AXValue,.cgPoint,&p),
              AXValueGetValue(dim as! AXValue,.cgSize,&size),size.width > 0,size.height > 0 else {return nil}
        return CGRect(origin:p,size:size)
    }
    private static func atCenter(_ item: Button) throws -> Bool {
        let system = AXUIElementCreateSystemWide()
        var live: AXUIElement?, owner:pid_t = -1
        guard AXUIElementCopyElementAtPosition(system,Float(item.rect.midX),Float(item.rect.midY),&live) == .success,
              let live, AXUIElementGetPid(live,&owner) == .success else {
            throw error("Punto centrale non verificabile. Nessuna pressione.")
        }
        guard owner == item.pid, CFEqual(live,item.node) else {return false}
        guard let window = value(live,kAXWindowAttribute) else {throw ControlError.targetUnavailable}
        return CFEqual(window,item.window)
    }
    private static func checkFocus(_ bundle:String, _ pid:pid_t? = nil) throws -> pid_t {
        guard AXIsProcessTrusted(), CGPreflightScreenCaptureAccess(),
              let app=NSWorkspace.shared.frontmostApplication, app.activationPolicy == .regular,
              app.bundleIdentifier == bundle, bundle != Bundle.main.bundleIdentifier,
              !app.isTerminated,!app.isHidden, pid == nil || pid == app.processIdentifier else {
            throw error("Serve l’app richiesta in primo piano e i permessi di lettura e controllo.")
        }
        return app.processIdentifier
    }
    // Fail on a partial traversal rather than treating an incomplete set as unique.
    private static func scan(_ bundle:String) throws -> [Button] {
        let pid = try checkFocus(bundle)
        let root = AXUIElementCreateApplication(pid)
        // The application timeout alone does not bound calls on child nodes.
        let system = AXUIElementCreateSystemWide()
        guard AXUIElementSetMessagingTimeout(system,0.08) == .success else {throw ControlError.targetUnavailable}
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
                let title: String? = try optional(node,kAXTitleAttribute)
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

    func inspect(_ bundle:String) throws -> [String:Any] {
        invalidate()
        let buttons=try Self.scan(bundle)
        let expiry=Self.now+12
        let rows:[[String:Any]]=buttons.map { b in
            var data:[String:Any]=["label":b.label,"display_id":b.display,"enabled":b.enabled]
            if b.enabled && buttons.filter({$0.label==b.label}).count==1 {
                let key=UUID().uuidString
                tickets[key]=Ticket(button:b,deadline:expiry)
                data["button_id"]=key
            }
            return data
        }
        return ["buttons":rows,"expires_in_seconds":12]
    }

    func consume(bundle:String,id:String,label:String) throws -> Button {
        defer {invalidate()}
        guard let ticket=tickets[id],ticket.deadline>Self.now,
              ticket.button.bundle==bundle,ticket.button.label==label else {
            throw Self.error("Pulsante non confermato o riferimento scaduto. Rileggi i pulsanti.")
        }
        try Self.verify(ticket.button)
        return ticket.button
    }

    static func verify(_ item:Button) throws {
        _ = try checkFocus(item.bundle,item.pid)
        let matches=try scan(item.bundle).filter{$0.label==item.label}
        guard matches.count==1,let other=matches.first,item.sameTarget(as:other),
              try atCenter(item) else {throw error("Pulsante cambiato, non attivo, nascosto o ambiguo. Nessuna pressione.")}
    }
    static func press(_ item:Button) throws {
        _ = try checkFocus(item.bundle,item.pid)
        let system = AXUIElementCreateSystemWide()
        guard AXUIElementSetMessagingTimeout(system,0.08) == .success else {throw ControlError.targetUnavailable}
        defer { AXUIElementSetMessagingTimeout(system,0) }
        guard CGPreflightPostEventAccess(),CGPreflightScreenCaptureAccess(),try atCenter(item), bounds(item.node) == item.rect,
              value(item.node,kAXTitleAttribute) as? String == item.label,
              value(item.node,kAXEnabledAttribute) as? Bool == true else {throw ControlError.targetUnavailable}
        // Address this element, never blindly click the coordinate under it.
        // AppKit animates native buttons before returning. A read timeout
        // must never trigger a second press when an action already arrived.
        guard AXUIElementSetMessagingTimeout(item.node,0.85) == .success else {throw ControlError.targetUnavailable}
        defer { AXUIElementSetMessagingTimeout(item.node,0) }
        let status = AXUIElementPerformAction(item.node,kAXPressAction as CFString)
        guard status == .success else {
            throw error("Esito della pressione non confermato (\(status.rawValue)). Verifica il risultato senza ripetere il comando.")
        }
    }
}
