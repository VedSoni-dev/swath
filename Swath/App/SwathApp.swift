import SwiftUI

@main
struct SwathApp: App {
    @State private var library: Library

    init() {
        #if targetEnvironment(macCatalyst)
        // The Mac build exists only for development and always uses sample files. It has no path to the real library.
        #if DEBUG
        let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["SWATH_SAMPLES"] ?? "/nonexistent")
        _library = State(initialValue: Library(photos: SampleSource(folder: folder), book: SampleContactBook()))
        #else
        fatalError("Swath is an iPhone app.")
        #endif
        #else
        _library = State(initialValue: Library(photos: PhotoKitSource(), book: SystemContactBook()))
        #endif
    }

    var body: some Scene {
        WindowGroup { RootView().environment(library).tint(Color.accentColor).modifier(Debug.Look()) }
    }
}

struct RootView: View {
    enum Tab: String { case clean, months, contacts, settings }
    @Environment(Library.self) private var library
    @Environment(\.scenePhase) private var scene
    @AppStorage("welcomed") private var welcomed = false
    @State private var tab = Tab.clean
    @State private var gate = Publik.Gate()

    var body: some View {
        @Bindable var library = library
        Group {
            if gate.isOpen {
                TabView(selection: $tab) {
                    HomeView(path: Debug.pile).tabItem { Label("Clean", systemImage: "sparkle.magnifyingglass") }.tag(Tab.clean)
                    MonthsView(path: Debug.month).tabItem { Label("Months", systemImage: "calendar") }.tag(Tab.months)
                    ContactsView().tabItem { Label("Contacts", systemImage: "person.2") }.tag(Tab.contacts)
                    SettingsView().tabItem { Label("Settings", systemImage: "gearshape") }.tag(Tab.settings)
                }
                .fullScreenCover(isPresented: Binding(get: { !welcomed }, set: { welcomed = !$0 })) { WelcomeView { welcomed = true } }
            } else {
                PublikGateView(gate: gate)
            }
        }
        .alert("That didn't work", isPresented: Binding(get: { library.problem != nil }, set: { if !$0 { library.problem = nil } })) {
            Button("OK") {}
        } message: { Text(library.problem ?? "") }
        .onChange(of: scene) { _, now in if now == .active { Task { await library.refresh() } } }
        .task { await gate.run() }
        #if targetEnvironment(macCatalyst)
        .onAppear {
            for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                scene.sizeRestrictions?.minimumSize = CGSize(width: 402, height: 874)
                scene.sizeRestrictions?.maximumSize = CGSize(width: 402, height: 874)
            }
        }
        #endif
        .task {
            if let start = Debug.tab { welcomed = true; tab = start }
            #if DEBUG
            if UserDefaults.standard.string(forKey: "screen") == "welcome" { welcomed = false }
            #endif
            if Debug.scans { library.scan() }
        }
    }
}

/// Opens a given screen for screenshots in development builds. Always inert in a release.
enum Debug {
    #if DEBUG
    /// `-look light|dark` and `-big YES`, to check appearances without changing the Mac's own settings.
    struct Look: ViewModifier {
        func body(content: Content) -> some View {
            let look = UserDefaults.standard.string(forKey: "look"), big = UserDefaults.standard.bool(forKey: "big")
            content.preferredColorScheme(look == "light" ? .light : look == "dark" ? .dark : nil)
                .transformEnvironment(\.dynamicTypeSize) { if big { $0 = .accessibility2 } }
        }
    }
    private static var screen: String? { UserDefaults.standard.string(forKey: "screen") }
    static var scans: Bool { screen != nil && screen != "start" }
    static var tab: RootView.Tab? {
        guard let screen, screen != "welcome" else { return nil }
        return RootView.Tab(rawValue: screen) ?? (screen.hasPrefix("20") ? .months : .clean)
    }
    static var pile: [Pile] { screen.flatMap(Pile.init).map { [$0] } ?? [] }
    static var month: [String] { screen.flatMap { $0.hasPrefix("20") ? [$0] : nil } ?? [] }
    #else
    typealias Look = EmptyModifier
    static let scans = false
    static let tab: RootView.Tab? = nil
    static let pile: [Pile] = []
    static let month: [String] = []
    #endif
}
