import AppKit
import ApplicationServices

@MainActor
enum ChatSnapshotDestination {
    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }

    private static func failure(_ message: String) -> NSError {
        NSError(domain: "JarvisaSnapshot", code: 1,
            userInfo: [NSLocalizedDescriptionKey: message + " L’immagine è negli appunti: puoi incollarla nella chat con ⌘V."])
    }

    static func attachPNG(_ data: Data) async throws {
        let clipboard = NSPasteboard.general
        clipboard.clearContents()
        guard clipboard.setData(data, forType: .png) else {
            throw NSError(domain: "JarvisaSnapshot", code: 2,
                userInfo: [NSLocalizedDescriptionKey: "Impossibile copiare lo snapshot negli appunti."])
        }
        guard AXIsProcessTrusted() else { throw failure("Autorizza Jarvisa Control in Accessibilità.") }
        guard let app = NSWorkspace.shared.runningApplications.first(where: {
            $0.bundleIdentifier == "com.openai.codex" || $0.bundleIdentifier == "com.openai.chat"
        }) else { throw failure("Apri la conversazione nell’app ChatGPT.") }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetAttributeValue(root, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
        app.activate(options: [.activateIgnoringOtherApps])
        let deadline = Date().addingTimeInterval(3)
        while NSWorkspace.shared.frontmostApplication?.processIdentifier != app.processIdentifier && Date() < deadline {
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier else {
            throw failure("ChatGPT non è in primo piano.")
        }
        try await Task.sleep(nanoseconds: 200_000_000)
        guard let windowValue = attribute(root, kAXFocusedWindowAttribute), CFGetTypeID(windowValue) == AXUIElementGetTypeID() else {
            throw failure("Apri una finestra di ChatGPT con la chat.")
        }
        let window = unsafeBitCast(windowValue, to: AXUIElement.self)
        let labels: Set<String> = ["Lavora con Codex", "Work with Codex", "Lavora con ChatGPT", "Work with ChatGPT", "Chiedi a ChatGPT", "Ask ChatGPT", "Chiedi qualsiasi cosa", "Ask anything", "Invia un messaggio a ChatGPT", "Message ChatGPT"]
        var candidates: [AXUIElement] = []
        var visited = 0
        func scan(_ element: AXUIElement, depth: Int) {
            visited += 1
            guard visited <= 6000, depth <= 50 else { return }
            let role = attribute(element, kAXRoleAttribute) as? String
            let description = attribute(element, kAXDescriptionAttribute) as? String ?? ""
            if role == kAXTextAreaRole && labels.contains(description) {
                candidates.append(element)
            }
            for child in attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? [] {
                scan(child, depth: depth + 1)
            }
        }
        scan(window, depth: 0)
        guard candidates.count == 1, let composer = candidates.first else {
            throw failure("Non riesco a individuare un unico campo del messaggio di ChatGPT.")
        }
        guard AXUIElementSetAttributeValue(composer, kAXFocusedAttribute as CFString, kCFBooleanTrue) == .success else {
            throw failure("Non riesco a selezionare il campo del messaggio.")
        }
        try await Task.sleep(nanoseconds: 100_000_000)
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier,
              let focused = attribute(root, kAXFocusedUIElementAttribute), CFEqual(focused, composer) else {
            throw failure("Il focus è cambiato: incolla nella chat manualmente.")
        }
        guard let down = CGEvent(keyboardEventSource: nil, virtualKey: 9, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: 9, keyDown: false) else {
            throw failure("Non riesco a inviare il comando Incolla.")
        }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }
}
