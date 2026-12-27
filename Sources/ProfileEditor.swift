import SwiftUI

struct ProfileEditor: View {
    let onSave: (ProfileSet) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var original: ProfileSet?
    @State private var draft = ProfileSet()
    @State private var selected = "general"
    @State private var message = ""
    private let accent = Color(red: 0.35, green: 0.86, blue: 0.73)

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Profili di risposta").font(.title2.bold())
            Text("Scegli un profilo per le app compatibili. Music Analyze usa sempre Studio dalla chiamata successiva.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: 18) {
                VStack(spacing: 10) {
                    ScrollView {
                        VStack(spacing: 4) {
                            ForEach(draft.profiles) { profile in
                                Button {
                                    selected = profile.id
                                    message = ""
                                } label: {
                                    HStack {
                                        Text(profile.label.isEmpty ? "Senza nome" : profile.label)
                                            .lineLimit(1)
                                        Spacer()
                                        if profile.id == draft.active {
                                            Image(systemName: "checkmark.circle.fill")
                                                .foregroundStyle(accent).accessibilityLabel("Attivo")
                                        }
                                    }
                                    .padding(9).contentShape(Rectangle())
                                    .background(profile.id == selected ? accent.opacity(0.13) : Color.clear,
                                                in: RoundedRectangle(cornerRadius: 8))
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                    Button(action: add) { Label("Nuovo profilo", systemImage: "plus") }
                        .disabled(draft.profiles.count >= 20)
                }.frame(width: 177)
                Divider()
                if let item = draft.profiles.first(where: { $0.id == selected }) {
                    // Resolve by stable ID on every edit, including callbacks arriving
                    // during a selection change or deletion.
                    ProfileFields(profile: Binding(get: {
                        draft.profiles.first(where: { $0.id == item.id }) ?? item
                    }, set: { updated in
                        guard let index = draft.profiles.firstIndex(where: { $0.id == item.id }) else { return }
                        draft.profiles[index] = updated
                        message = ""
                    }))
                    .id(item.id)
                    .safeAreaInset(edge: .bottom, spacing: 12) {
                        HStack {
                            Button(item.id == draft.active ? "Profilo attivo" : "Rendi attivo") {
                                draft.active = item.id
                            }.disabled(item.id == draft.active)
                            Spacer()
                            if !item.builtIn {
                                Button("Rimuovi", role: .destructive) {
                                    selected = "general"
                                    if draft.active == item.id { draft.active = "general" }
                                    draft.profiles.removeAll { $0.id == item.id }
                                    message = ""
                                }
                            }
                        }
                    }
                }
            }.frame(height: 320).disabled(original == nil)
            Divider()
            HStack {
                Text(message.isEmpty ? "I profili restano su questo Mac. Il plugin legge solo le preferenze attive." : message)
                    .font(.callout).foregroundColor(message.isEmpty ? .secondary : .orange)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Annulla") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Salva", action: save).keyboardShortcut(.defaultAction)
                    .disabled(original == nil)
            }
        }
        .padding(24).frame(width: 675).preferredColorScheme(.dark).tint(accent)
        .onAppear {
            do {
                let values = try ProfileStore.local.read()
                original = values
                draft = values
                selected = values.active
            } catch { message = error.localizedDescription }
        }
    }

    private func add() {
        var index = 1
        while draft.profiles.contains(where: { $0.label.lowercased() == "profilo \(index)" }) {
            index += 1
        }
        let profile = ResponseProfile(id: UUID().uuidString, label: "Profilo \(index)")
        draft.profiles.append(profile)
        selected = profile.id
        message = ""
    }

    private func save() {
        guard let original else { return }
        do {
            let saved = try ProfileStore.local.save(draft, replacing: original)
            onSave(saved)
            dismiss()
        } catch { message = error.localizedDescription }
    }
}

private struct ProfileFields: View {
    @Binding var profile: ResponseProfile

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            if profile.builtIn {
                Text(profile.label).font(.headline)
            } else {
                LabeledContent("Profilo") {
                    TextField("Nome del profilo", text: $profile.label)
                        .textFieldStyle(.roundedBorder).frame(width: 190)
                }
            }
            LabeledContent("Nome dell’assistente") {
                TextField("Nome", text: $profile.assistantName)
                    .textFieldStyle(.roundedBorder).frame(width: 190)
            }
            LabeledContent("Lingua delle risposte") {
                Picker("Lingua", selection: $profile.language) {
                    ForEach(ResponseProfile.languages.keys.sorted(), id: \.self) { code in
                        Text(ResponseProfile.languages[code] ?? code).tag(code)
                    }
                }.labelsHidden().frame(width: 190)
            }
            Stepper("Attesa dopo la tua frase · \(profile.pauseSeconds) s", value: $profile.pauseSeconds, in: 1...5)
            Stepper("Durata massima · \(profile.maxSeconds) s", value: $profile.maxSeconds, in: 5...10)
            Toggle("Solo testo durante la riproduzione", isOn: $profile.quietPlayback)
            Text("Un suggerimento per volta. Le app compatibili gestiscono voce e riproduzione. I permessi del Mac restano separati.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
