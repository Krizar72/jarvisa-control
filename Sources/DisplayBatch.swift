import Foundation
import CoreGraphics
import CoreVideo
import ImageIO
import ScreenCaptureKit

@MainActor
enum DisplayBatch {
    private typealias Reply = [[String: Any]]
    private typealias Layout = [CGDirectDisplayID: CGRect]

    static func capture(_ ids: [CGDirectDisplayID]) async throws -> [[String: Any]] {
        try Task.checkCancellation()
        guard #available(macOS 14.0, *) else {
            throw failure("La cattura simultanea richiede macOS 14. Usa capture_screen.")
        }
        guard (1...3).contains(ids.count), Set(ids).count == ids.count else {
            throw failure("Seleziona da uno a tre monitor distinti.")
        }
        let job = Job(ids: ids, layout: try layout(for: ids))
        defer { withExtendedLifetime(job) {} }
        let result = try await withTaskCancellationHandler(operation: {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { (reply: CheckedContinuation<Reply, Error>) in
                job.start(reply)
            }
        }, onCancel: {
            Task { @MainActor in job.finish(.failure(CancellationError())) }
        })
        try Task.checkCancellation()
        guard try layout(for: ids) == job.initial else { throw failure("Disposizione dei monitor cambiata.") }
        return result
    }

    private static func layout(for ids: [CGDirectDisplayID]) throws -> Layout {
        guard CGPreflightScreenCaptureAccess() else { throw failure("Registrazione schermo non autorizzata.") }
        var active = [CGDirectDisplayID](repeating: 0, count: 32)
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(UInt32(active.count), &active, &count) == .success, count < 32 else {
            throw failure("Impossibile verificare i monitor attivi.")
        }
        var map = Layout()
        for id in active.prefix(Int(count)) { map[id] = CGDisplayBounds(id) }
        guard ids.allSatisfy({ map[$0]?.isEmpty == false }) else { throw failure("Monitor selezionato non disponibile.") }
        return map
    }

    private static func failure(_ message: String) -> NSError {
        NSError(domain: "JarvisaControl", code: 14, userInfo: [NSLocalizedDescriptionKey: message])
    }

    @available(macOS 14.0, *)
    @MainActor
    private final class Job {
        let ids: [CGDirectDisplayID]
        let initial: Layout
        private var reply: CheckedContinuation<Reply, Error>?
        private var items: [CGDirectDisplayID: [String: Any]] = [:]
        private let deadline = DispatchTime.now() + 6

        init(ids: [CGDirectDisplayID], layout: Layout) {
            self.ids = ids
            self.initial = layout
        }

        func start(_ reply: CheckedContinuation<Reply, Error>) {
            self.reply = reply
            DispatchQueue.main.asyncAfter(deadline: deadline) { [weak self] in
                self?.finish(.failure(failure("Tempo scaduto durante la cattura dei monitor.")))
            }
            SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: true) { [weak self] content, error in
                Task { @MainActor in self?.request(content, error) }
            }
        }

        // All completion paths, including late framework callbacks, meet on the main actor.
        func finish(_ result: Result<Reply, Error>) {
            guard let reply else { return }
            self.reply = nil
            items.removeAll()
            reply.resume(with: result)
        }

        private func request(_ content: SCShareableContent?, _ error: Error?) {
            guard reply != nil else { return }
            do {
                guard let content else { throw error ?? failure("Monitor non accessibili.") }
                guard DispatchTime.now() < deadline, try layout(for: ids) == initial else {
                    throw failure("Disposizione dei monitor cambiata o tempo scaduto.")
                }
                let selected = ids.compactMap { id in content.displays.first { $0.displayID == id } }
                guard selected.count == ids.count else { throw failure("Monitor selezionato non condivisibile.") }
                let excluded = content.applications.filter {
                    $0.processID == ProcessInfo.processInfo.processIdentifier || $0.bundleIdentifier == Bundle.main.bundleIdentifier
                }
                for display in selected {
                    let id = display.displayID
                    guard let bounds = initial[id] else { throw failure("Monitor non disponibile.") }
                    let filter = SCContentFilter(display: display, excludingApplications: excluded, exceptingWindows: [])
                    let config = SCStreamConfiguration()
                    let scale = min(2, 1440 / max(bounds.width, 1))
                    config.width = max(2, Int(bounds.width * scale))
                    config.height = max(2, Int(bounds.height * scale))
                    config.pixelFormat = kCVPixelFormatType_32BGRA
                    config.showsCursor = true
                    config.capturesAudio = false
                    SCScreenshotManager.captureImage(contentFilter: filter, configuration: config) { [weak self] image, error in
                        guard let image else {
                            Task { @MainActor in self?.finish(.failure(error ?? failure("Cattura non riuscita."))) }
                            return
                        }
                        guard let job = self else { return }
                        let date = Date()
                        DispatchQueue.global(qos: .userInitiated).async {
                            let data = NSMutableData()
                            let destination = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil)
                            if let destination { CGImageDestinationAddImage(destination, image, nil) }
                            let png = destination.flatMap { CGImageDestinationFinalize($0) ? data.base64EncodedString() : nil }
                            Task { @MainActor in job.receive(id, image.width, image.height, date, png) }
                        }
                    }
                }
            } catch { finish(.failure(error)) }
        }

        private func receive(_ id: CGDirectDisplayID, _ width: Int, _ height: Int, _ date: Date, _ png: String?) {
            guard reply != nil else { return }
            do {
                guard let png, let bounds = initial[id], items[id] == nil else { throw failure("Immagine non valida.") }
                guard DispatchTime.now() < deadline, try layout(for: ids) == initial else {
                    throw failure("Disposizione dei monitor cambiata o tempo scaduto.")
                }
                let metadata: [String: Any] = [
                    "frontmost_app": Foreground.payload,
                    "display_id": id, "image_width": width, "image_height": height,
                    "width_points": bounds.width, "height_points": bounds.height,
                    "origin_x": bounds.minX, "origin_y": bounds.minY,
                    "captured_at": ISO8601DateFormatter().string(from: date),
                    "coordinates": "Mouse x/y are logical points measured from the selected display's upper-left corner. Scale image coordinates by width_points/image_width and height_points/image_height."
                ]
                let json = try JSONSerialization.data(withJSONObject: metadata, options: [.sortedKeys])
                items[id] = ["content": [
                    ["type": "text", "text": String(decoding: json, as: UTF8.self)],
                    ["type": "image", "mimeType": "image/png", "data": png]
                ], "structuredContent": metadata, "isError": false]
                if items.count == ids.count { finish(.success(ids.compactMap { items[$0] })) }
            } catch { finish(.failure(error)) }
        }
    }
}
