import Foundation
import CoreGraphics

var checks = 0
func check(_ condition: @autoclosure () -> Bool, _ label: String) {
    checks += 1
    guard condition() else { fputs("FAIL: \(label)\n", stderr); exit(1) }
}
func rejects(_ point: CGPoint, bounds: CGRect) {
    do { _ = try ControlCore.globalPoint(local: point, displayBounds: bounds); check(false, "invalid point accepted") }
    catch { check(true, "point rejected") }
}

let bounds = CGRect(x: -1920, y: -180, width: 1920, height: 1080)
let point = try ControlCore.globalPoint(local: CGPoint(x: 400, y: 100), displayBounds: bounds)
check(point == CGPoint(x: -1520, y: -80), "secondary display origin")
rejects(CGPoint(x: -1, y: 0), bounds: bounds)
rejects(CGPoint(x: 1920, y: 0), bounds: bounds)
rejects(CGPoint(x: 0, y: 1080), bounds: bounds)
rejects(CGPoint(x: CGFloat.nan, y: 0), bounds: bounds)
rejects(CGPoint(x: CGFloat.infinity, y: 0), bounds: bounds)
let rect = ControlCore.imageRect(image: CGSize(width: 2880, height: 1800), container: CGSize(width: 800, height: 600))
check(rect == CGRect(x: 0, y: 50, width: 800, height: 500), "Retina preview letterbox")
check(ControlCore.previewPoint(CGPoint(x: 200, y: 10), rect: rect, displaySize: CGSize(width: 1440, height: 900)) == nil, "padding must not select screen coordinate")
let mapped = ControlCore.previewPoint(CGPoint(x: 400, y: 300), rect: rect, displaySize: CGSize(width: 1440, height: 900))
check(mapped == CGPoint(x: 720, y: 450), "preview maps pixels to logical points")
check(ControlCore.imageRect(image: .zero, container: CGSize(width: 10, height: 10)) == .zero, "empty frame")
let moveOnly = try ControlCore.mouseEvents(.move, at: point)
check(moveOnly.map(\.type) == [.mouseMoved], "move has exactly one motion and no button transitions")
check(moveOnly[0].location == point, "move preserves secondary display coordinates")
let single = try ControlCore.mouseEvents(.click, at: point)
check(single.map(\.type) == [.mouseMoved, .leftMouseDown, .leftMouseUp], "click balanced pairs")
let events = try ControlCore.mouseEvents(.doubleClick, at: point)
check(events.map(\.type) == [.mouseMoved, .leftMouseDown, .leftMouseUp, .leftMouseDown, .leftMouseUp], "double click balanced pairs")
check(events[3].getIntegerValueField(.mouseEventClickState) == 2, "second click state")
check(events.allSatisfy { $0.location == point }, "global mouse coordinates")
let right = try ControlCore.mouseEvents(.rightClick, at: point)
check(right.map(\.type) == [.mouseMoved, .rightMouseDown, .rightMouseUp], "right click")
let copy = try ControlCore.keyEvents(.copy)
check(copy.map(\.type) == [.keyDown, .keyUp], "keyboard balanced pair")
check(copy.allSatisfy { $0.flags.contains(.maskCommand) }, "command modifier")
check(copy[0].getIntegerValueField(.keyboardEventKeycode) == 8, "copy key code")
for character: Character in ["è", "🎵", "👨‍👩‍👧‍👦"] {
    let pair = try ControlCore.textEvents(character)
    for event in pair {
        var actual = 0
        var units = [UniChar](repeating: 0, count: 64)
        event.keyboardGetUnicodeString(maxStringLength: units.count, actualStringLength: &actual, unicodeString: &units)
        check(String(decoding: units.prefix(actual), as: UTF16.self) == String(character), "Unicode round trip \(character)")
    }
}
let newline = try ControlCore.textEvents("\n")
let tab = try ControlCore.textEvents("\t")
check(newline[0].getIntegerValueField(.keyboardEventKeycode) == 36, "newline maps to Return")
check(tab[0].getIntegerValueField(.keyboardEventKeycode) == 48, "tab maps to Tab")
func checkProfiles() throws {
    let fm = FileManager.default
    let tmp = fm.temporaryDirectory.appendingPathComponent("jarvisa-tests-" + UUID().uuidString)
    defer { try? fm.removeItem(at: tmp) }
    let store = ProfileStore(url: tmp.appendingPathComponent("profiles-v2.json"))
    let initial = try store.read()
    check(initial.active == "general" && initial.current.assistantName == "Jarvisa", "neutral default")
    check(!fm.fileExists(atPath: store.url.path), "reading does not write")
    check(initial.profiles[1].quietPlayback && initial.profiles[1].assistantName == "Jennifer", "separate studio")
    let fixture = ResponseProfile(id: UUID().uuidString, label: "Disegno", assistantName: "Zoé",
                                  language: "fr", pauseSeconds: 1, maxSeconds: 5, quietPlayback: true)
    var changed = initial
    changed.profiles.append(fixture)
    changed.active = fixture.id
    let written = try store.save(changed, replacing: initial)
    let reread = try store.read()
    check(written == changed && reread == changed && reread.current == fixture, "profile round trip")
    check(reread.profiles[1] == .studio, "Studio independent of active profile")
    let attributes = try fm.attributesOfItem(atPath: store.url.path)
    check((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o600, "private file")
    let client = reread.current.clientPreferences
    check(client["oneSuggestion"] as? Bool == true && client["label"] == nil, "local title stays private")
    let data = try Data(contentsOf: store.url)
    let saved = try JSONSerialization.jsonObject(with: data) as! [String: Any]
    check(Set(saved.keys) == ["active", "version", "profiles"], "root allowlist")
    let profiles = saved["profiles"] as! [[String: Any]]
    for fields in profiles {
        check(Set(fields.keys) == ["id","label","assistantName","language","pauseSeconds","maxSeconds","quietPlayback"],
              "profile excludes machine state and secrets")
    }
    check((try? store.save(initial, replacing: initial)) == nil, "reject stale save")
    func reject(_ reason: String, edit: (inout ProfileSet) -> Void) {
        var bad = changed
        edit(&bad)
        check((try? store.save(bad, replacing: changed)) == nil, reason)
    }
    reject("unsupported version") { $0.version = 3 }
    reject("active profile missing") { $0.active = "not-a-profile" }
    reject("duplicate profile") { $0.profiles.append(.general) }
    reject("missing Studio") { $0.profiles.remove(at: 1) }
    reject("unknown language") { $0.profiles[0].language = "zz" }
    reject("name with newline") { $0.profiles[0].assistantName = "Jo\nRun" }
    reject("malformed name") { $0.profiles[0].assistantName = "<script>" }
    reject("duplicate label") { $0.profiles[2].label = "STUDIO" }
    reject("invalid pause") { $0.profiles[1].pauseSeconds = 0 }
    reject("invalid duration") { $0.profiles[1].maxSeconds = 11 }
    let after = try Data(contentsOf: store.url)
    check(after == data, "failed writes preserve the original")
    let corrupt = Data("{broken".utf8)
    try corrupt.write(to: store.url, options: .atomic)
    check((try? store.read()) == nil, "reject corrupt file")
    check((try? store.save(initial, replacing: initial)) == nil, "do not replace corrupt file")
    let preserved = try Data(contentsOf: store.url)
    check(preserved == corrupt, "keep corrupt file for manual recovery")
}
try checkProfiles()
print("PASS: \(checks) checks · coordinates, Retina preview, paired mouse events, shortcuts, Unicode, profiles and privacy.")
print("These checks construct events; they do not test system delivery or screen capture.")
