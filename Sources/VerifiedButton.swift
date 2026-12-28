import AppKit
import ApplicationServices

@MainActor
final class VerifiedButtons: VisibleButtonReader {
    private struct Ticket {
        let button: Button
        let deadline: TimeInterval
    }

    private var tickets = [String:Ticket]()
    func invalidate() { tickets.removeAll() }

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
