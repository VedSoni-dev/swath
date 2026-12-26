// Sign in with publik and usage counting, the iPhone version of the module at https://publikhq.com/sdk/publik.swift.md
// (which is written for macOS). It runs when the build carries Swath/Resources/publik-app-token.txt, which is public by
// design. Delete that file before building and Swath opens straight away and makes no network request at all.
//
// It never sees photos, videos or contacts. This file is the only networking code in the app.
import Foundation
import Security
import SwiftUI
import WebKit

enum Publik {
    static let appSlug = "swath"
    static var appVersion: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0" }
    #if DEBUG
    /// scripts/fake-publik.py stands in for publik when testing the sign-in.
    static let origin = ProcessInfo.processInfo.environment["PUBLIK_ORIGIN"] ?? "https://publikhq.com"
    #else
    static let origin = "https://publikhq.com"
    #endif

    static let appToken: String = Bundle.main.url(forResource: "publik-app-token", withExtension: "txt")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) }?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    static var isBundled: Bool {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "nogate") { return false }   // the simulator tests start past the sign-in
        #endif
        return appToken.hasPrefix("pat_")
    }

    struct Install: Codable { var key: String; var installID: String; var embedURL: String?; var claimed = false }
    struct Failure: LocalizedError { let message: String; var errorDescription: String? { message } }

    // MARK: the key, in the Keychain, on this iPhone only. Should the Keychain refuse it, a protected file holds it instead:
    // without either, every launch would ask for a new sign-in.

    private static var file: URL { Folder.url(.applicationSupportDirectory).appendingPathComponent("publik.json") }

    private static var query: [CFString: Any] { [kSecClass: kSecClassGenericPassword, kSecAttrService: "publik", kSecAttrAccount: appSlug] }
    static func load() -> Install? {
        var out: CFTypeRef?
        guard SecItemCopyMatching(query.merging([kSecReturnData: true]) { $1 } as CFDictionary, &out) == errSecSuccess, let data = out as? Data else {
            return (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Install.self, from: $0) }
        }
        return try? JSONDecoder().decode(Install.self, from: data)
    }
    static func save(_ install: Install?) {
        SecItemDelete(query as CFDictionary)
        try? FileManager.default.removeItem(at: file)
        guard let install, let data = try? JSONEncoder().encode(install) else { return }
        let added = SecItemAdd(query.merging([kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]) { $1 } as CFDictionary, nil)
        if added != errSecSuccess { try? data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
    }

    // MARK: requests

    private static func request(_ method: String, _ path: String, body: [String: Any]? = nil, key: String? = nil) async throws -> (Int, [String: Any]) {
        var request = URLRequest(url: URL(string: origin + path)!, timeoutInterval: 20)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        if let key { request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
        if let body { request.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let (data, response) = try await URLSession.shared.data(for: request)
        return ((response as? HTTPURLResponse)?.statusCode ?? 0, (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:])
    }

    /// Registers this install. It sends a random ID, the app version and "iPhone", not the phone's name.
    static func provision() async throws -> Install {
        let prior = load()
        var id = prior?.installID ?? UUID().uuidString.lowercased()
        for _ in 0..<2 {
            let (status, body) = try await request("POST", "/api/v1/installs", body: [
                "app_token": appToken, "app_slug": appSlug, "app_version": appVersion, "os": "ios", "arch": "arm64",
                "device_name": "iPhone", "install_id": id, "disclosure_version": 1, "dialects": ["chat_completions"]])
            let error = body["error"] as? [String: Any]
            if status == 200 || status == 201, let key = body["key"] as? String ?? (status == 200 ? prior?.key : nil) {
                let install = Install(key: key, installID: body["install_id"] as? String ?? id, embedURL: body["embed_url"] as? String)
                save(install)
                return install
            }
            guard status == 200 || error?["type"] as? String == "install_revoked" else {
                throw Failure(message: error?["message"] as? String ?? "publik could not set up this iPhone (\(status)).")
            }
            id = UUID().uuidString.lowercased()
        }
        throw Failure(message: "publik could not set up this iPhone.")
    }

    /// (status, signed in?, sign-in page)
    static func wallet(_ key: String) async throws -> (status: Int, claimed: Bool?, embedURL: String?) {
        let (status, body) = try await request("GET", "/api/v1/wallet", key: key)
        return (status, (body["claim_state"] as? String).map { $0 == "claimed" }, body["embed_url"] as? String)
    }

    static func send(_ event: String) async {
        guard let install = load() else { return }
        let answer = try? await request("POST", "/api/v1/telemetry", body: ["v": 1, "app": appSlug, "install_id": install.installID, "event": event,
                                                                    "app_version": appVersion, "os": "ios", "arch": "arm64"], key: install.key)
        #if DEBUG
        print("publik telemetry:", event, answer?.0 ?? -1)
        #endif
    }

    // MARK: the gate

    @MainActor @Observable
    final class Gate {
        enum State: Equatable { case checking, signIn(URL), unreachable(String), open }
        private(set) var state: State = Publik.isBundled ? .checking : .open
        var isOpen: Bool { state == .open }
        private var counting = false

        func run() async {
            guard Publik.isBundled else { return }
            // Someone who signed in before gets in without a connection.
            if Publik.load()?.claimed == true { open(); return }
            state = .checking
            do {
                var install: Install
                if let known = Publik.load() { install = known } else { install = try await Publik.provision() }
                var wallet = try await Publik.wallet(install.key)
                if wallet.status == 401 {
                    Publik.save(nil)
                    install = try await Publik.provision()
                    wallet = try await Publik.wallet(install.key)
                }
                if wallet.claimed == true {
                    install.claimed = true
                    Publik.save(install)
                    open()
                } else if let text = wallet.embedURL ?? install.embedURL, text.hasPrefix(Publik.origin + "/embed/claim/"), let url = URL(string: text) {
                    state = .signIn(url)
                } else { state = .unreachable("publik did not answer as expected. Try again.") }
            } catch is URLError { state = .unreachable("publik is not reachable. Check your connection.") }
            catch { state = .unreachable(error.localizedDescription) }
        }

        private func open() {
            state = .open
            guard !counting else { return }
            counting = true
            Task(priority: .background) {
                await Publik.send("app_opened")
                while true {
                    try? await Task.sleep(for: .seconds(1800))
                    if UIApplication.shared.applicationState == .active { await Publik.send("active_session") }
                }
            }
        }
    }
}

struct PublikGateView: View {
    let gate: Publik.Gate
    @State private var page: Page?
    private struct Page: Identifiable { let id = UUID(); let url: URL }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Spacer()
            Tile(symbol: "sparkle.magnifyingglass").scaleEffect(1.8, anchor: .leading).padding(.bottom, 14)
            Text("Sign in with publik").font(.largeTitle.bold())
            Text(message).foregroundStyle(.secondary)
            Text("Your photos and contacts stay on this iPhone either way.").foregroundStyle(.secondary)
            Spacer()
            switch gate.state {
            case .signIn(let url): Button("Sign in with publik") { page = Page(url: url) }.buttonStyle(.main)
            case .unreachable: Button("Retry") { Task { await gate.run() } }.buttonStyle(.main)
            default: ProgressView().frame(maxWidth: .infinity)
            }
        }
        .padding(24)
        .background { MeadowBackground() }
        .sheet(item: $page, onDismiss: { Task { await gate.run() } }) { page in
            NavigationStack {
                SignInPage(url: page.url) { self.page = nil }
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { self.page = nil } } }
                    .navigationBarTitleDisplayMode(.inline)
            }
        }
    }

    private var message: String {
        if case .unreachable(let text) = gate.state { return text }
        return "Swath is free on publik. Sign in once to start."
    }
}

/// publik's own sign-in page. Its cookies are thrown away when the sheet closes.
private struct SignInPage: UIViewRepresentable {
    let url: URL
    let done: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator(done) }
    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = context.coordinator
        view.load(URLRequest(url: url))
        return view
    }
    func updateUIView(_ view: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate {
        private let done: () -> Void
        init(_ done: @escaping () -> Void) { self.done = done }
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            ["https", "about", "blob", "data"].contains(action.request.url?.scheme ?? "") || action.request.url?.absoluteString.hasPrefix(Publik.origin) == true ? .allow : .cancel
        }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            if webView.url?.absoluteString.hasPrefix(Publik.origin + "/embed/done") == true { done() }
        }
    }
}
