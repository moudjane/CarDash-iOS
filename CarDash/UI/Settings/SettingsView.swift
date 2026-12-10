import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    @Query private var trips: [Trip]
    @State private var confirmWipe = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Dongle OBD2") {
                    LabeledContent("État") {
                        switch model.phase {
                        case .idle: Text("Non connecté")
                        case .connecting: Text("Connexion…")
                        case .live: Text("Connecté").foregroundStyle(.green)
                        case .demo: Text("Démo").foregroundStyle(.orange)
                        }
                    }
                    if let last = model.lastDongle {
                        LabeledContent("Dernier dongle", value: last.name)
                    }
                    if let hz = model.refreshHz, model.isConnected {
                        LabeledContent("Rafraîchissement", value: "\(Fmt.dec(hz)) Hz")
                    }
                    if model.isConnected {
                        NavigationLink("Données brutes") { RawDataList() }
                        Button("Déconnecter", role: .destructive) { model.disconnect() }
                    } else if model.lastDongle != nil {
                        Button("Oublier ce dongle", role: .destructive) { model.forgetDongle() }
                    }
                }

                Section {
                    LabeledContent("Localisation") {
                        switch model.location.status {
                        case .active: Text("Active").foregroundStyle(.green)
                        case .denied: Text("Refusée").foregroundStyle(.orange)
                        case .unavailable: Text("Pas de signal")
                        case .notStarted: Text("Pendant la conduite")
                        }
                    }
                    if model.location.status == .denied, let url = URL(string: UIApplication.openSettingsURLString) {
                        Link("Autoriser dans Réglages", destination: url)
                    }
                } header: {
                    Text("Carte des trajets")
                } footer: {
                    Text("La position du téléphone est suivie seulement quand le dongle est connecté, pour dessiner le trajet sur une carte. Elle reste sur ton iPhone.")
                }

                Section {
                    Toggle("Mode démo", isOn: Binding(get: { model.phase == .demo }, set: { _ in model.toggleDemo() }))
                        .disabled(model.phase == .live)
                } footer: {
                    Text("Une conduite simulée, pour voir le tableau de bord sans voiture. Elle n'est pas enregistrée dans les trajets.")
                }

                ServerSection()

                Section("Véhicule") {
                    LabeledContent("Modèle", value: "Yaris III Hybride 100h")
                    LabeledContent("Réservoir", value: "\(Fmt.int(ToyotaPIDs.tankLitres)) L")
                    LabeledContent("Batterie hybride", value: "NiMH, 10 blocs")
                }

                Section {
                    LabeledContent("Trajets enregistrés", value: "\(trips.count)")
                    Button("Supprimer tous les trajets", role: .destructive) { confirmWipe = true }
                        .disabled(trips.isEmpty)
                } header: {
                    Text("Trajets")
                } footer: {
                    Text("Chaque trajet s'enregistre de la connexion du dongle à sa déconnexion. Les trajets de moins de 200 m et de moins de 5 min ne sont pas gardés.")
                }

                Section("À propos") {
                    LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—")
                    Text("CarDash n'est pas affilié à Toyota. Les données viennent d'un dongle ELM327 Bluetooth LE.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Réglages")
            .confirmationDialog("Supprimer les \(trips.count) trajets ?", isPresented: $confirmWipe, titleVisibility: .visible) {
                Button("Tout supprimer", role: .destructive) {
                    try? context.delete(model: Trip.self)
                    try? context.save()
                }
            }
        }
    }
}

/// Server address, API key and upload state.
struct ServerSection: View {
    @Environment(AppModel.self) private var model
    @Query(filter: #Predicate<Trip> { $0.syncedAt == nil }) private var unsynced: [Trip]
    @State private var testResult: String?
    @State private var testing = false

    var body: some View {
        @Bindable var sync = model.sync
        Section {
            TextField("https://cardash.moudjane.dev/api", text: $sync.serverURL)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .onChange(of: sync.serverURL) { testResult = nil }
            SecureField("Clé d'API", text: $sync.apiKey)
                .onChange(of: sync.apiKey) { testResult = nil }
            Button {
                testing = true
                Task {
                    testResult = await sync.testConnection()
                    testing = false
                }
            } label: {
                LabeledContent("Tester la connexion") {
                    if testing { ProgressView() } else if let testResult {
                        Text(testResult).foregroundStyle(testResult == "Connecté" ? .green : .orange)
                    }
                }
            }
            .disabled(!sync.isConfigured || testing)
            LabeledContent("Trajets à envoyer", value: "\(unsynced.count)")
            LabeledContent("Dernier envoi") { statusText(sync.status) }
            Button("Envoyer maintenant") { sync.syncPending() }
                .disabled(!sync.isConfigured || unsynced.isEmpty)
        } header: {
            Text("Serveur")
        } footer: {
            Text("Les trajets sont envoyés à la fin de chaque trajet et à l'ouverture de l'app. La clé reste dans le trousseau de l'iPhone.")
        }
    }

    @ViewBuilder private func statusText(_ status: TripSync.Status) -> some View {
        switch status {
        case .idle: Text("—")
        case .sending(let left): Text("Envoi… (\(left))")
        case .done(let date): Text(date.formatted(date: .omitted, time: .shortened)).foregroundStyle(.green)
        case .failed(let message): Text(message).foregroundStyle(.orange)
        }
    }
}

/// Raw PID values (standard + Toyota) with their raw answer, for checking formulas.
struct RawDataList: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            Section("Standard (mode 01)") { ForEach(model.standardReadings) { row($0) } }
            Section("Toyota (mode 21)") { ForEach(model.toyotaReadings, id: \.name) { row($0) } }
        }
        .navigationTitle("Données brutes")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ r: PidReading) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(r.name)
                Spacer()
                Text(r.value.map { "\(Fmt.dec($0)) \(r.unit)" } ?? "—")
                    .monospacedDigit()
                    .foregroundStyle(r.value == nil ? .secondary : .primary)
            }
            Text("\(r.id)  ·  \(r.raw.replacingOccurrences(of: "\n", with: " "))")
                .font(.caption2.monospaced())
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
    }
}

/// Sheet version of the raw data, opened from the dashboard toolbar.
struct RawDataView: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            RawDataList()
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Fermer", systemImage: "xmark") { dismiss() }
                    }
                }
        }
    }
}
