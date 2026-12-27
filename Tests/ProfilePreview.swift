import AppKit
import SwiftUI

// Renders the settings view offscreen without launching the control app.
// Run on defaults, never export a user's own profile.
@main
struct ProfilePreview {
    @MainActor static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        precondition(!FileManager.default.fileExists(atPath: ProfileStore.local.url.path))
        let preview = ProfileEditor { _ in preconditionFailure("Read-only preview") }
            .environment(\.colorScheme, .dark)
            .background(Color(red: 0.075, green: 0.085, blue: 0.10))
        let view = NSHostingView(rootView: preview)
        let size = view.fittingSize
        let box = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: box, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = view
        view.frame = box
        view.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        precondition(!window.isVisible)
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { fatalError() }
        view.cacheDisplay(in: view.bounds, to: rep)
        let data = rep.representation(using: .png, properties: [:])!
        precondition(data.count > 8000)
        try data.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
        print("Preferenze predefinite, pannello fuori schermo OK", size)
    }
}
