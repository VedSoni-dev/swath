import SwiftUI

struct SettingsView: View {
    @Environment(Library.self) private var library
    @AppStorage("matching") private var matching = Thresholds.Level.balanced.rawValue

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Matching", selection: $matching) {
                        Text("Strict").tag(Thresholds.Level.strict.rawValue)
                        Text("Balanced").tag(Thresholds.Level.balanced.rawValue)
                        Text("Loose").tag(Thresholds.Level.loose.rawValue)
                    }
                    .pickerStyle(.segmented)
                } header: { Text("Retakes and blurry photos") } footer: { Text("Strict groups only shots that are nearly the same. Loose finds more, and gets more wrong.") }
                Section("Privacy") {
                    Label("Photos, videos and contacts are only read on this iPhone. Swath never uploads them.", systemImage: "iphone")
                    if Publik.isBundled { Label("Signing in with publik counts how many people open Swath. It sends the app version and a random ID, never what's in your library.", systemImage: "person.crop.circle") }
                    SettingsLink()
                }
                Section("About") {
                    NavigationLink("What no app can clear") { LimitsView() }
                    NavigationLink("Credits and licenses") { CreditsView() }
                    Link("Source code", destination: URL(string: "https://github.com/VedSoni-dev/swath")!)
                    LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
                }
            }
            .meadow().navigationTitle("Settings")
            .onChange(of: matching) { library.applyThresholds() }
        }
    }
}

struct CreditsView: View {
    var body: some View {
        ScrollView {
            Text(Bundle.main.url(forResource: "Licenses", withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "")
                .font(.footnote).textSelection(.enabled).padding(16).frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle("Credits").navigationBarTitleDisplayMode(.inline)
    }
}
