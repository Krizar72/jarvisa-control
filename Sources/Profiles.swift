import Foundation

// Only conversational preferences are serializable. Permissions, targets, input
// and captured content belong to the running process and never to this file.
struct ResponseProfile: Codable, Equatable, Identifiable {
    let id: String
    var label: String
    var assistantName = "Jarvisa"
    var language = "it"
    var pauseSeconds = 3
    var maxSeconds = 10
    var quietPlayback = false

    static let languages = ["it": "Italiano", "en": "English", "fr": "Français",
                            "de": "Deutsch", "es": "Español", "pt": "Português"]
    static let general = ResponseProfile(id: "general", label: "Generale")
    static let studio = ResponseProfile(id: "studio", label: "Studio",
                                        assistantName: "Jennifer", quietPlayback: true)
    var builtIn: Bool { id == "general" || id == "studio" }

    // The local label may contain a project name. Clients receive only the
    // currently selected preferences and cannot enumerate other profiles.
    var clientPreferences: [String: Any] {
        ["id": id, "assistantName": assistantName, "language": language,
         "pauseSeconds": pauseSeconds, "maxSeconds": maxSeconds,
         "quietPlayback": quietPlayback, "oneSuggestion": true]
    }
}

struct ProfileSet: Codable, Equatable {
    var version = 2
    var active = "general"
    var profiles: [ResponseProfile] = [.general, .studio]

    var current: ResponseProfile {
        profiles.first(where: { $0.id == active }) ?? .general
    }

    enum Problem: LocalizedError {
        case invalid, name, duplicate, unavailable, changed
        var errorDescription: String? {
            switch self {
            case .invalid: return "Configurazione dei profili non valida."
            case .name: return "Usa da 1 a 32 caratteri, con lettere, numeri, spazi, apostrofi o trattini."
            case .duplicate: return "Scegli un nome diverso per ogni profilo."
            case .unavailable: return "Impossibile leggere i profili. Il file originale è rimasto invariato."
            case .changed: return "I profili sono cambiati in un’altra finestra. Riapri le impostazioni."
            }
        }
    }

    func validated() throws -> Self {
        guard version == 2, (2...20).contains(profiles.count) else { throw Problem.invalid }
        let ids = Set(profiles.map(\.id))
        guard ids.count == profiles.count, ids.contains("general"), ids.contains("studio"),
              ids.contains(active) else { throw Problem.invalid }
        let letters = CharacterSet.letters
        let allowed = letters.union(.decimalDigits).union(.nonBaseCharacters)
            .union(CharacterSet(charactersIn: " -’'"))
        func name(_ string: String) throws -> String {
            let clean = string.trimmingCharacters(in: .whitespaces)
            guard (1...32).contains(clean.count), clean.utf8.count <= 160,
                  clean.rangeOfCharacter(from: letters) != nil,
                  clean.unicodeScalars.allSatisfy({ allowed.contains($0) })
            else { throw Problem.name }
            return clean
        }
        var result = self
        var labels = Set<String>()
        for (index, item) in profiles.enumerated() {
            guard item.builtIn || UUID(uuidString: item.id) != nil,
                  ResponseProfile.languages[item.language] != nil,
                  (1...5).contains(item.pauseSeconds), (5...10).contains(item.maxSeconds)
            else { throw Problem.invalid }
            result.profiles[index].assistantName = try name(item.assistantName)
            let label = try name(item.label)
            guard labels.insert(label.lowercased()).inserted else { throw Problem.duplicate }
            result.profiles[index].label = label
        }
        return result
    }
}

struct ProfileStore {
    let url: URL
    static let local = ProfileStore(url: FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Jarvisa Control", isDirectory: true)
        .appendingPathComponent("profiles-v2.json"))

    func read() throws -> ProfileSet {
        guard FileManager.default.fileExists(atPath: url.path) else { return ProfileSet() }
        do {
            let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
            guard values.isRegularFile == true, values.isSymbolicLink != true,
                  let size = values.fileSize, size <= 65_536 else { throw ProfileSet.Problem.unavailable }
            return try JSONDecoder().decode(ProfileSet.self, from: Data(contentsOf: url)).validated()
        } catch { throw ProfileSet.Problem.unavailable }
    }

    // A failed read cannot silently reset a user's preferences, including when
    // the file was saved by a newer release.
    func save(_ set: ProfileSet, replacing original: ProfileSet) throws -> ProfileSet {
        let clean = try set.validated()
        guard try read() == original else { throw ProfileSet.Problem.changed }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(clean)
        let fm = FileManager.default
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                               attributes: [.posixPermissions: 0o700])
        try data.write(to: url, options: .atomic)
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        return clean
    }
}
