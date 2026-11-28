// crewers.app — a Mac app for crewers: the chat opens in its own window (no browser),
// first run is two buttons (Claude Code, sign-in) and then the same window turns into the chat.
// The app carries a copy of this repo in Contents/Resources/crewers and runs its install.sh
// non-interactively. Phone access is a separate, optional window.
import SwiftUI
import ServiceManagement
import WebKit
import CoreImage.CIFilterBuiltins
import UserNotifications
import CryptoKit
import Security

let KO = (Locale.preferredLanguages.first ?? "en").hasPrefix("ko")
func L(_ en: String, _ ko: String) -> String { KO ? ko : en }

let home = FileManager.default.homeDirectoryForCurrentUser.path
let CK = ProcessInfo.processInfo.environment["CREWERS_HOME"] ?? home + "/crewers"
let RES = (Bundle.main.resourcePath ?? ".") + "/crewers"
let PATHS = [home + "/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"]
let TS_APP = "/Applications/Tailscale.app/Contents/MacOS/Tailscale"

extension Notification.Name {
    static let crewersReload = Notification.Name("crewersReload")
    static let crewersOpenRoom = Notification.Name("crewersOpenRoom")
    static let crewersOpenTheme = Notification.Name("crewersOpenTheme")
}

/// Mac notifications: shown even while the app is in front only if the window is hidden (the page decides);
/// a click opens the room.
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifier()
    func start() {
        let c = UNUserNotificationCenter.current(); c.delegate = self
        c.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }
    func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification,
                                withCompletionHandler h: @escaping (UNNotificationPresentationOptions) -> Void) { h([.banner, .sound]) }
    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse, withCompletionHandler h: @escaping () -> Void) {
        let room = r.notification.request.content.userInfo["room"] as? String
        DispatchQueue.main.async { NotificationCenter.default.post(name: .crewersOpenRoom, object: room) }
        h()
    }
}

func which(_ name: String) -> String? {
    PATHS.map { $0 + "/" + name }.first { FileManager.default.isExecutableFile(atPath: $0) }
}

func readTrim(_ path: String) -> String {
    ((try? String(contentsOfFile: path, encoding: .utf8)) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
}

/// Runs a program directly (no shell, so folder names can't break or mix into commands) with a clean PATH;
/// output lines go to `onLine`. No stdin (no terminal questions).
@discardableResult
func run(_ exe: String, _ args: [String] = [], env extra: [String: String] = [:], onLine: @escaping (String) -> Void = { _ in }) async -> Int32 {
    await withCheckedContinuation { cont in
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = args
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = PATHS.joined(separator: ":")
        for (k, v) in extra { env[k] = v }
        p.environment = env
        p.standardInput = FileHandle.nullDevice
        let pipe = Pipe()
        p.standardOutput = pipe; p.standardError = pipe
        let done = DispatchGroup(); var code: Int32 = -1
        done.enter(); done.enter()
        p.terminationHandler = { pr in code = pr.terminationStatus; done.leave() }
        do { try p.run() } catch { cont.resume(returning: -1); return }
        // Read on a background thread; every line is queued to the main thread BEFORE the result is,
        // so callers that collect output (auth status, sign-in link) always see all of it.
        DispatchQueue.global(qos: .userInitiated).async {
            let fh = pipe.fileHandleForReading
            var rest = Data()
            func emit(_ d: Data, final: Bool) {
                rest.append(d)
                while let i = rest.firstIndex(of: 10) {
                    let line = String(decoding: rest[rest.startIndex..<i], as: UTF8.self); rest = Data(rest[(i + 1)...])
                    DispatchQueue.main.async { onLine(line) }
                }
                if final && !rest.isEmpty { let line = String(decoding: rest, as: UTF8.self); rest = Data(); DispatchQueue.main.async { onLine(line) } }
            }
            while true { let d = fh.availableData; if d.isEmpty { break }; emit(d, final: false) }
            emit(Data(), final: true)
            done.leave()
        }
        done.notify(queue: .main) { cont.resume(returning: code) }   // after the reader queued every line

    }
}

@MainActor
final class Model: ObservableObject {
    @Published var checked = false
    @Published var hasClaude = false
    @Published var installed = false
    @Published var updateBuild = 0          // newer build offered by the update address (0 = none)
    @Published var updating = ""
    @Published var updateError = ""         // shown in the update bar when an update did not go through
    @Published var signedIn = false
    @Published var account = ""             // the crew's Claude sign-in (email), shown only in Settings on this Mac
    @Published var plan = ""
    @Published var phoneOn = false
    @Published var hasTailscale = false
    @Published var host = ""     // private https host on the Tailscale network, when phone access is on
    @Published var code = ""     // entry code a new phone types once
    @Published var busy = ""
    @Published var log: [String] = []
    @Published var openAtLogin = SMAppService.mainApp.status == .enabled

    var ready: Bool { hasClaude && installed && signedIn }
    var crewersCmd: String { CK + "/server/crewers" }

    /// same rule as bin/crewers: the port in the LaunchAgent, else 8750 (CREWERS_PORT overrides, for tests)
    var port: String {
        if let p = ProcessInfo.processInfo.environment["CREWERS_PORT"], Int(p) != nil { return p }
        let pl = home + "/Library/LaunchAgents/io.crewers.server.plist"
        if let d = NSDictionary(contentsOfFile: pl), let e = d["EnvironmentVariables"] as? [String: Any],
           let p = e["CREWERS_PORT"] as? String, Int(p) != nil { return p }
        return "8750"
    }

    /// The app carries a newer copy than ~/crewers? (stamp = app version written after each install/update)
    var appVersion: String { (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "" }
    var needsUpdate: Bool { installed && !appVersion.isEmpty && readTrim(CK + "/server/app-version") != appVersion }
    func stampVersion() { try? (appVersion + "\n").write(toFile: CK + "/server/app-version", atomically: true, encoding: .utf8) }

    /// After installing a new app, copy its server and page into ~/crewers and restart the server (keeps staff, chats, phone settings).
    func updateIfNeeded() {
        guard needsUpdate else { return }
        step(L("Updating Crewers…", "Crewers 새 버전으로 바꾸는 중…")) {
            let rc = await self.run("/bin/bash", [RES + "/install.sh"], env: ["CREWERS_UPDATE_ONLY": "1", "CREWERS_SKIP_LOGIN": "1", "CREWERS_NO_OPEN": "1", "CREWERS_HOME": CK])
            if rc == 0 {
                self.stampVersion()
                for _ in 0..<20 { if await self.isUp() { break }; try? await Task.sleep(nanoseconds: 500_000_000) }
                NotificationCenter.default.post(name: .crewersReload, object: nil)
            } else { self.say(L("Update failed — see the lines above.", "새 버전으로 못 바꿨어요 — 위 줄을 봐 주세요.")) }
        }
    }

    // MARK: app updates
    // Only when the build sets CrewersUpdateURL (an https address). The app asks <url>/latest.json, and on "Update"
    // downloads <url>/crewers.dmg, checks its sha256, Apple's notarization and that it is signed by the same team as
    // this app, then swaps /Applications/crewers.app after quitting and opens the new one.
    var updateURL: String { (Bundle.main.object(forInfoDictionaryKey: "CrewersUpdateURL") as? String) ?? "" }
    var myBuild: Int { Int(appVersion) ?? 0 }
    private var updateSha = ""

    func checkUpdate() async {
        guard updateURL.hasPrefix("https://"), let u = URL(string: updateURL + "/latest.json") else { return }
        var rq = URLRequest(url: u); rq.cachePolicy = .reloadIgnoringLocalCacheData; rq.timeoutInterval = 15
        guard let (d, r) = try? await URLSession.shared.data(for: rq), (r as? HTTPURLResponse)?.statusCode == 200,
              let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let b = j["build"] as? Int, let sha = j["sha256"] as? String, sha.count == 64 else { return }
        if b > myBuild { updateSha = sha.lowercased(); updateBuild = b } else { updateBuild = 0 }
    }

    func applyUpdate() {
        guard updateBuild > 0, updating.isEmpty, let u = URL(string: updateURL + "/crewers.dmg") else { return }
        updating = L("Downloading…", "받는 중…"); updateError = ""
        Task { @MainActor in
            let fm = FileManager.default
            let dir = fm.temporaryDirectory.appendingPathComponent("crewers-update-" + UUID().uuidString)
            let mnt = dir.appendingPathComponent("mnt"), newApp = dir.appendingPathComponent("crewers.app")
            @MainActor func fail(_ why: String) { self.say(why); self.updateError = why; self.updating = ""; NSSound.beep() }
            do { try fm.createDirectory(at: mnt, withIntermediateDirectories: true) } catch { return fail("\(error.localizedDescription)") }
            guard let (tmp, r) = try? await URLSession.shared.download(from: u), (r as? HTTPURLResponse)?.statusCode == 200,
                  let data = try? Data(contentsOf: tmp) else { return fail(L("Download failed.", "받지 못했어요.")) }
            let got = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            guard got == updateSha else { return fail(L("The file did not match — not installed.", "파일이 맞지 않아요 — 설치하지 않았어요.")) }
            let dmg = dir.appendingPathComponent("crewers.dmg")
            do { try data.write(to: dmg) } catch { return fail("\(error.localizedDescription)") }
            self.updating = L("Checking…", "확인하는 중…")
            guard await self.run("/usr/bin/hdiutil", ["attach", "-nobrowse", "-readonly", "-noautoopen", "-mountpoint", mnt.path, dmg.path]) == 0 else { return fail(L("Could not open the update.", "새 버전을 열지 못했어요.")) }
            let appName = ((try? fm.contentsOfDirectory(atPath: mnt.path)) ?? []).first { $0.lowercased() == "crewers.app" } ?? "crewers.app"
            let src = mnt.appendingPathComponent(appName).path
            let signed = await self.run("/usr/bin/codesign", ["--verify", "--deep", "--strict", src]) == 0
            let gk = await self.run("/usr/sbin/spctl", ["-a", "-t", "exec", src]) == 0
            let srcTeam = await self.teamID(src), myTeam = await self.teamID(Bundle.main.bundlePath)
            let sameTeam = !srcTeam.isEmpty && srcTeam == myTeam
            var copied = false
            if signed && gk && sameTeam { copied = await self.run("/usr/bin/ditto", [src, newApp.path]) == 0 }
            await self.run("/usr/bin/hdiutil", ["detach", "-quiet", mnt.path])
            guard signed && gk && sameTeam else { return fail(L("The update is not signed by Crewers — not installed.", "Crewers가 서명한 새 버전이 아니에요 — 설치하지 않았어요.")) }
            guard copied else { return fail(L("Could not copy the update.", "새 버전을 복사하지 못했어요.")) }
            // check the copy again (it is what we install)
            let copyOK = await self.run("/usr/bin/codesign", ["--verify", "--deep", "--strict", newApp.path]) == 0
            let copyTeam = await self.teamID(newApp.path)
            guard copyOK && copyTeam == myTeam else { return fail(L("The copied update failed the check — not installed.", "복사한 새 버전이 검사를 통과하지 못했어요 — 설치하지 않았어요.")) }
            // swap now, in this process (a helper left behind after we quit can be stopped by macOS together with the app):
            // a running app's bundle can be moved; then open the new copy as a new instance and quit this one.
            self.updating = L("Installing…", "설치하는 중…")
            let dest = URL(fileURLWithPath: Bundle.main.bundlePath), old = dir.appendingPathComponent("old.app")
            do { try fm.moveItem(at: dest, to: old) } catch { return fail(L("Could not replace the app: ", "앱을 바꾸지 못했어요: ") + error.localizedDescription) }
            if await self.run("/usr/bin/ditto", [newApp.path, dest.path]) != 0 {
                try? fm.removeItem(at: dest)
                if (try? fm.moveItem(at: old, to: dest)) == nil {
                    return fail(L("Could not install the update or put the old app back. Download crewers.dmg again and install it.",
                                  "새 버전을 넣지 못했고 원래 앱도 되돌리지 못했어요. crewers.dmg를 다시 받아 설치해 주세요."))
                }
                return fail(L("Could not install the update — kept the current version.", "새 버전을 넣지 못했어요 — 지금 버전을 그대로 둬요."))
            }
            self.updating = L("Restarting…", "다시 켜는 중…")
            let cfg = NSWorkspace.OpenConfiguration(); cfg.createsNewApplicationInstance = true
            do { _ = try await NSWorkspace.shared.openApplication(at: dest, configuration: cfg) }
            catch { return fail(L("Installed. Please open Crewers again.", "설치했어요. Crewers를 다시 열어 주세요.")) }
            NSApp.terminate(nil)
        }
    }

    /// Team ID from the code signature itself (Security framework; no output parsing). "" when unsigned or unreadable.
    private func teamID(_ path: String) async -> String {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(URL(fileURLWithPath: path) as CFURL, [], &code) == errSecSuccess, let c = code else { return "" }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(c, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let d = info as? [String: Any] else { return "" }
        return d[kSecCodeInfoTeamIdentifier as String] as? String ?? ""
    }

    func say(_ s: String) { log.append(s); if log.count > 400 { log.removeFirst(log.count - 400) } }

    func refresh() async {
        hasClaude = which("claude") != nil
        installed = FileManager.default.fileExists(atPath: CK + "/server/crewers-server")
            && FileManager.default.fileExists(atPath: home + "/Library/LaunchAgents/io.crewers.server.plist")
        host = readTrim(CK + "/server/public-host")
        phoneOn = !host.isEmpty
        code = readTrim(CK + "/server/entry-code.txt")
        hasTailscale = which("tailscale") != nil || FileManager.default.isExecutableFile(atPath: TS_APP)
        if hasClaude && FileManager.default.fileExists(atPath: CK + "/.claude-home") {
            var out = ""
            await run(which("claude")!, ["auth", "status"], env: ["CLAUDE_CONFIG_DIR": CK + "/.claude-home"]) { out += $0 }
            signedIn = out.range(of: #""loggedIn":\s*true"#, options: .regularExpression) != nil
            let j = (try? JSONSerialization.jsonObject(with: Data(out.utf8))) as? [String: Any]
            account = signedIn ? (j?["email"] as? String ?? "") : ""
            plan = signedIn ? (j?["subscriptionType"] as? String ?? "") : ""
        } else { signedIn = false; account = ""; plan = "" }
        checked = true
        if busy.isEmpty && needsUpdate { updateIfNeeded() }
    }

    func step(_ name: String, _ body: @escaping () async -> Void) {
        guard busy.isEmpty else { return }
        busy = name
        Task { await body(); await refresh(); busy = "" }
    }

    func installClaude() {
        step(L("Installing Claude Code…", "Claude Code 설치 중…")) {
            await self.run("/bin/bash", ["-c", "curl -fsSL https://claude.ai/install.sh | bash"])   // fixed official URL, no paths inside
        }
    }

    /// install.sh from the bundled copy, never asking anything: phone off/on is chosen by the button.
    private func installer(phone: Bool) async -> Int32 {
        let rc = await run("/bin/bash", [RES + "/install.sh"], env: ["CREWERS_SKIP_LOGIN": "1", "CREWERS_NO_OPEN": "1",
                                              "CREWERS_PHONE": phone ? "1" : "0", "CREWERS_HOME": CK])
        if rc == 0 { stampVersion() }
        return rc
    }

    func signIn() {
        step(L("Signing in…", "로그인 중…")) {
            if !self.installed {
                self.say(L("Setting up ~/crewers …", "~/crewers 준비 중…"))
                if await self.installer(phone: false) != 0 { self.say(L("Setup failed — see the lines above.", "준비 실패 — 위 줄을 봐 주세요.")); return }
            }
            self.say(L("Your browser opens for the agents' Claude sign-in.", "브라우저가 열려요. AI 직원이 쓸 Claude 로그인을 해 주세요."))
            guard let cl = which("claude") else { return }
            await self.run(cl, ["auth", "login"], env: ["CLAUDE_CONFIG_DIR": CK + "/.claude-home"])
        }
    }

    func phone() {
        step(L("Turning on phone access…", "폰 접속 켜는 중…")) {
            if await self.installer(phone: true) != 0 { self.say(L("Phone setup failed — is Tailscale signed in?", "폰 접속 실패 — Tailscale에 로그인돼 있나요?")) }
        }
    }

    /// Settings → Account: sign the crew out, then (switch) sign in again in the browser with another Claude account.
    func switchAccount(signInAgain: Bool) {
        step(signInAgain ? L("Switching account…", "계정 바꾸는 중…") : L("Signing out…", "로그아웃 중…")) {
            guard let cl = which("claude") else { return }
            let env = ["CLAUDE_CONFIG_DIR": CK + "/.claude-home"]
            await self.run(cl, ["auth", "logout"], env: env)
            if signInAgain {
                self.say(L("Your browser opens. Sign in with the account the crew should use.", "브라우저가 열려요. 직원들이 쓸 계정으로 로그인해 주세요."))
                await self.run(cl, ["auth", "login"], env: env)
            }
        }
    }

    func stop() { Task { await run(crewersCmd, ["stop"]); await refresh() } }
    func start() { Task { await run(crewersCmd, ["start"]); await refresh() } }

    func isUp() async -> Bool {
        var r = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/")!); r.timeoutInterval = 2
        return (try? await URLSession.shared.data(for: r)) != nil
    }

    /// One-time local sign-in link from the server (10 min, single use). It stays inside this process:
    /// read through a private pipe, never written to the log or shown.
    func chatURL() async -> URL? {
        if !(await isUp()) { await run(crewersCmd, ["start"]) }
        var out = ""
        await run(CK + "/server/crewers-server", ["url"], env: ["CREWERS_HOME": CK, "CREWERS_PORT": port], onLine: { out += $0 })
        let s = out.trimmingCharacters(in: .whitespacesAndNewlines)
        guard s.hasPrefix("http://127.0.0.1:\(port)/?t="), !s.contains("\n") else { return nil }
        return URL(string: s)
    }

    func setOpenAtLogin(_ on: Bool) {
        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch { say("\(error.localizedDescription)") }
        openAtLogin = SMAppService.mainApp.status == .enabled
    }

    @discardableResult
    private func run(_ exe: String, _ args: [String] = [], env: [String: String] = [:]) async -> Int32 {
        await crewers.run(exe, args, env: env) { [weak self] line in self?.say(line) }
    }
    @discardableResult
    private func run(_ exe: String, _ args: [String] = [], env: [String: String] = [:], onLine: @escaping (String) -> Void) async -> Int32 {
        await crewers.run(exe, args, env: env, onLine: onLine)
    }
}

// MARK: - chat window

/// Keeps the window on our own local server. Every other address opens in the default browser;
/// file links download to ~/Downloads; alert/confirm/prompt and the file picker are native.
@MainActor
final class Web: NSObject, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate, WKScriptMessageHandler {
    let port: String
    let link: () async -> URL?
    weak var view: WKWebView?
    var popups: [NSWindow] = []
    var dest: [ObjectIdentifier: URL] = [:]
    var tries = 0

    init(port: String, link: @escaping () async -> URL?) {
        self.port = port; self.link = link
        super.init()
        NotificationCenter.default.addObserver(forName: .crewersReload, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.load() }
        }
        NotificationCenter.default.addObserver(forName: .crewersOpenTheme, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.view?.evaluateJavaScript("window.crewersOpenTheme && window.crewersOpenTheme()") }
        }
        NotificationCenter.default.addObserver(forName: .crewersOpenRoom, object: nil, queue: .main) { [weak self] n in
            guard let id = n.object as? String else { return }
            Task { @MainActor in self?.openRoom(id) }
        }
    }

    /// The page calls window.webkit.messageHandlers.crewers.postMessage({type:"notify", title, body, room})
    /// for a new message while the window is hidden. Only our own local page may do it; text is shortened.
    func userContentController(_ c: WKUserContentController, didReceive msg: WKScriptMessage) {
        guard local(msg.frameInfo.request.url), msg.frameInfo.isMainFrame,
              let d = msg.body as? [String: Any], d["type"] as? String == "notify" else { return }
        let n = UNMutableNotificationContent()
        if UserDefaults.standard.bool(forKey: "hideNotifyText") {   // like KakaoTalk: no sender, no text in Notification Center
            n.title = "Crewers"; n.body = L("New message", "새 메시지가 있어요")
        } else {
            n.title = String((d["title"] as? String ?? "Crewers").prefix(60))
            n.body = String((d["body"] as? String ?? "").prefix(120))
        }
        n.sound = .default
        if let r = d["room"] as? String, r.count <= 80 { n.userInfo = ["room": r] }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: n, trigger: nil))
    }

    /// clicked notification → bring the window forward and open that room (id passed as JSON data, never as code)
    func openRoom(_ id: String) {
        guard let v = view, let j = try? JSONSerialization.data(withJSONObject: [id]), let a = String(data: j, encoding: .utf8) else { return }
        v.window?.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
        v.evaluateJavaScript("window.crewersOpenRoom && window.crewersOpenRoom(" + a + "[0])")
    }

    func local(_ u: URL?) -> Bool {
        guard let u = u else { return false }
        return u.scheme == "http" && u.host == "127.0.0.1" && u.port.map(String.init) == port
    }

    func load() {
        Task {
            if let u = await link() { view?.load(URLRequest(url: u)); return }
            tries += 1
            view?.loadHTMLString("<body style='font:14px -apple-system;color:#888;display:grid;place-items:center;height:90vh'>"
                + L("Starting Crewers…", "Crewers 켜는 중…") + "</body>", baseURL: nil)
            if tries < 15 { try? await Task.sleep(nanoseconds: 2_000_000_000); load() }
        }
    }

    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        if a.shouldPerformDownload { decisionHandler(.download); return }
        let u = a.request.url
        if local(u) || u?.absoluteString == "about:blank" || u?.scheme == "blob" { decisionHandler(.allow); return }
        if a.targetFrame?.isMainFrame ?? true, let u = u, ["http", "https", "mailto"].contains(u.scheme ?? "") { NSWorkspace.shared.open(u) }
        decisionHandler(.cancel)
    }

    func webView(_ w: WKWebView, didFinish n: WKNavigation!) { if local(w.url) { tries = 0 } }
    func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { retryLater(e) }
    func webView(_ w: WKWebView, didFail n: WKNavigation!, withError e: Error) { retryLater(e) }
    private func retryLater(_ e: Error) {
        let ns = e as NSError   // not failures: a link handed to the browser (-999) or a file download (WebKit 102)
        if (ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled) || (ns.domain == "WebKitErrorDomain" && ns.code == 102) { return }
        guard tries < 15 else { return }
        tries += 1
        Task { @MainActor in try? await Task.sleep(nanoseconds: 1_500_000_000); self.load() }
    }

    func webView(_ w: WKWebView, decidePolicyFor r: WKNavigationResponse, decisionHandler: @escaping @MainActor (WKNavigationResponsePolicy) -> Void) {
        decisionHandler(r.canShowMIMEType ? .allow : .download)
    }

    func webView(_ w: WKWebView, navigationAction: WKNavigationAction, didBecome d: WKDownload) { d.delegate = self }
    func webView(_ w: WKWebView, navigationResponse: WKNavigationResponse, didBecome d: WKDownload) { d.delegate = self }

    func download(_ d: WKDownload, decideDestinationUsing r: URLResponse, suggestedFilename name: String, completionHandler: @escaping @MainActor (URL?) -> Void) {
        let dir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        var safe = (name as NSString).lastPathComponent
        if safe.isEmpty || safe.hasPrefix(".") { safe = "download" + safe }
        var u = dir.appendingPathComponent(safe), i = 1
        while FileManager.default.fileExists(atPath: u.path) { u = dir.appendingPathComponent("\(i)-" + safe); i += 1 }
        dest[ObjectIdentifier(d)] = u
        completionHandler(u)
    }
    func downloadDidFinish(_ d: WKDownload) {
        if let u = dest.removeValue(forKey: ObjectIdentifier(d)) { NSWorkspace.shared.activateFileViewerSelecting([u]) }
    }

    /// target=_blank: our own pages (file viewer) open in a small window of their own; outside addresses in the browser
    func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures f: WKWindowFeatures) -> WKWebView? {
        guard let u = a.request.url else { return nil }
        if !local(u) {
            if ["http", "https", "mailto"].contains(u.scheme ?? "") { NSWorkspace.shared.open(u) }
            return nil
        }
        let v = WKWebView(frame: NSRect(x: 0, y: 0, width: 900, height: 700), configuration: c)
        v.navigationDelegate = self; v.uiDelegate = self
        let win = NSWindow(contentRect: v.frame, styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
        win.contentView = v; win.isReleasedWhenClosed = false; win.title = "Crewers"; win.center(); win.makeKeyAndOrderFront(nil)
        popups.removeAll { !$0.isVisible }; popups.append(win)
        return v
    }
    func webViewDidClose(_ w: WKWebView) { w.window?.close() }

    func webView(_ w: WKWebView, runJavaScriptAlertPanelWithMessage m: String, initiatedByFrame f: WKFrameInfo, completionHandler: @escaping @MainActor () -> Void) {
        let a = NSAlert(); a.messageText = m; a.runModal(); completionHandler()
    }
    func webView(_ w: WKWebView, runJavaScriptConfirmPanelWithMessage m: String, initiatedByFrame f: WKFrameInfo, completionHandler: @escaping @MainActor (Bool) -> Void) {
        let a = NSAlert(); a.messageText = m; a.addButton(withTitle: "OK"); a.addButton(withTitle: L("Cancel", "취소"))
        completionHandler(a.runModal() == .alertFirstButtonReturn)
    }
    func webView(_ w: WKWebView, runJavaScriptTextInputPanelWithPrompt p: String, defaultText d: String?, initiatedByFrame f: WKFrameInfo, completionHandler: @escaping @MainActor (String?) -> Void) {
        let a = NSAlert(); a.messageText = p
        let t = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24)); t.stringValue = d ?? ""; a.accessoryView = t
        a.addButton(withTitle: "OK"); a.addButton(withTitle: L("Cancel", "취소"))
        completionHandler(a.runModal() == .alertFirstButtonReturn ? t.stringValue : nil)
    }
    func webView(_ w: WKWebView, runOpenPanelWith p: WKOpenPanelParameters, initiatedByFrame f: WKFrameInfo, completionHandler: @escaping @MainActor ([URL]?) -> Void) {
        let o = NSOpenPanel(); o.allowsMultipleSelection = p.allowsMultipleSelection; o.canChooseDirectories = false
        o.begin { completionHandler($0 == .OK ? o.urls : nil) }
    }

    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { load() }
}

struct ChatView: NSViewRepresentable {
    @EnvironmentObject var m: Model
    func makeCoordinator() -> Web { let m = self.m; return Web(port: m.port, link: { await m.chatURL() }) }
    func makeNSView(context: Context) -> WKWebView {
        let c = WKWebViewConfiguration()
        c.websiteDataStore = .default()   // keeps the sign-in cookie between launches
        c.userContentController.add(context.coordinator, name: "crewers")
        let v = WKWebView(frame: .zero, configuration: c)
        v.navigationDelegate = context.coordinator; v.uiDelegate = context.coordinator
        v.setValue(false, forKey: "drawsBackground")
        context.coordinator.view = v
        context.coordinator.load()
        return v
    }
    func updateNSView(_ v: WKWebView, context: Context) {}
}

// MARK: - first run

struct StepRow: View {
    let n: Int; let title: String; let detail: String; let done: Bool
    let button: String?; let action: () -> Void; let enabled: Bool
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle().fill(done ? Color.green : Color.secondary.opacity(0.2)).frame(width: 26, height: 26)
                Text(done ? "✓" : "\(n)").font(.system(size: 13, weight: .bold)).foregroundColor(done ? .white : .primary)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 14, weight: .semibold))
                Text(detail).font(.system(size: 12)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if let b = button, !done { Button(b, action: action).disabled(!enabled) }
        }
    }
}

struct LogBox: View {
    @EnvironmentObject var m: Model
    var body: some View {
        if !m.log.isEmpty { ScrollViewReader { sv in
            ScrollView {
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(Array(m.log.enumerated()), id: \.offset) { i, l in Text(l).font(.system(size: 11, design: .monospaced)).id(i) }
                }.frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
            }
            .frame(height: 110).padding(6).background(Color.secondary.opacity(0.08)).cornerRadius(6)
            .onChange(of: m.log.count) { _, n in sv.scrollTo(n - 1) }
        } }
    }
}

/// Two steps. When both are done the main window turns into the chat by itself.
struct SetupView: View {
    @EnvironmentObject var m: Model
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Crewers").font(.system(size: 26, weight: .bold))
            Text(L("Chat with your AI agents in a messenger-style app.", "메신저 같은 화면으로 AI 에이전트와 대화해요."))
                .font(.system(size: 13)).foregroundColor(.secondary)
            StepRow(n: 1, title: "Claude Code", detail: m.hasClaude ? L("Found on this Mac.", "이 맥에 있어요.") : L("Needed to run your agents.", "에이전트를 돌리는 데 필요해요."),
                    done: m.hasClaude, button: L("Install", "설치"), action: m.installClaude, enabled: m.busy.isEmpty)
            StepRow(n: 2, title: L("Sign in to Claude", "Claude 로그인"),
                    detail: L("Your agents use their own Claude sign-in, kept apart from yours. The chat opens here right after.",
                              "AI 직원은 내 평소 Claude 설정과 따로 로그인해요. 끝나면 이 창에서 바로 대화가 열려요."),
                    done: m.installed && m.signedIn, button: L("Sign in", "로그인"), action: m.signIn, enabled: m.busy.isEmpty && m.hasClaude)
            if !m.busy.isEmpty { HStack { ProgressView().controlSize(.small); Text(m.busy).font(.system(size: 12)).foregroundColor(.secondary) } }
            LogBox()
        }
        .padding(22).frame(width: 480)
    }
}

struct MainView: View {
    @EnvironmentObject var m: Model
    var body: some View {
        Group {
            if !m.checked { ProgressView() }
            else if m.ready { ChatView() }
            else { SetupView().frame(maxWidth: .infinity, maxHeight: .infinity) }
        }
        .frame(minWidth: 380, minHeight: 480)
        .safeAreaInset(edge: .top, spacing: 0) {
            if m.updateBuild > 0 {
                HStack {
                    Text(!m.updating.isEmpty ? m.updating : !m.updateError.isEmpty ? m.updateError : L("A new version of Crewers is ready.", "Crewers 새 버전이 있어요."))
                        .font(.callout).foregroundColor(m.updateError.isEmpty || !m.updating.isEmpty ? .primary : .red)
                    Spacer()
                    Button(L("Update", "업데이트")) { m.applyUpdate() }.buttonStyle(.borderedProminent).disabled(!m.updating.isEmpty)
                }
                .padding(.horizontal, 14).padding(.vertical, 8).background(.bar)
            }
        }
        .task { if !m.checked { await m.refresh() } }
        .task { while !Task.isCancelled { await m.checkUpdate(); try? await Task.sleep(nanoseconds: 3 * 3600 * 1_000_000_000) } }
    }
}

// MARK: - phone (optional)

func qrImage(_ s: String) -> NSImage? {
    let f = CIFilter.qrCodeGenerator(); f.message = Data(s.utf8); f.correctionLevel = "M"
    guard let o = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)) else { return nil }
    let r = NSCIImageRep(ciImage: o); let i = NSImage(size: r.size); i.addRepresentation(r); return i
}

struct QRBox: View {
    let text: String; let caption: String
    var body: some View {
        VStack(spacing: 6) {
            if let i = qrImage(text) { Image(nsImage: i).interpolation(.none).resizable().frame(width: 140, height: 140) }
            Text(caption).font(.system(size: 11)).foregroundColor(.secondary).multilineTextAlignment(.center)
        }.frame(width: 170)
    }
}

struct PhoneView: View {
    @EnvironmentObject var m: Model
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(L("Use it on your phone", "폰에서도 쓰기")).font(.system(size: 20, weight: .bold))
            Text(L("Your phone reaches this Mac through Tailscale, a private network that only your own devices join. Nothing opens to the internet.",
                   "폰은 Tailscale(내 기기끼리만 잇는 개인 망)으로 이 맥에 닿아요. 인터넷에는 열리지 않아요."))
                .font(.system(size: 12)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            StepRow(n: 1, title: L("Tailscale on this Mac", "이 맥에 Tailscale"),
                    detail: m.hasTailscale ? L("Installed. Sign in from its menu bar icon.", "설치돼 있어요. 메뉴 막대 아이콘에서 로그인해 두세요.")
                                           : L("Install it and sign in.", "설치하고 로그인해요."),
                    done: m.hasTailscale, button: L("Download", "받기"),
                    action: { NSWorkspace.shared.open(URL(string: "https://tailscale.com/download/mac")!) }, enabled: true)
            StepRow(n: 2, title: L("Tailscale on your phone", "폰에 Tailscale"),
                    detail: L("Scan with the phone camera, install it, and sign in with the same account.", "폰 카메라로 찍어 설치하고 같은 계정으로 로그인해요."),
                    done: false, button: nil, action: {}, enabled: true)
            HStack(spacing: 24) {
                QRBox(text: "https://tailscale.com/download/ios", caption: "iPhone")
                QRBox(text: "https://tailscale.com/download/android", caption: "Android")
            }.frame(maxWidth: .infinity)
            StepRow(n: 3, title: L("Turn on phone access", "폰 접속 켜기"),
                    detail: L("Gives Crewers a private https address on your Tailscale network.", "Tailscale 안에서만 열리는 https 주소를 만들어요."),
                    done: m.phoneOn, button: L("Turn on", "켜기"), action: m.phone, enabled: m.busy.isEmpty && m.ready && m.hasTailscale)
            if m.phoneOn {
                StepRow(n: 4, title: L("Open it on the phone", "폰에서 열기"),
                        detail: L("Scan this, type the entry code once, then add it to the Home Screen so it opens like an app.",
                                  "이 QR을 찍고 입장 번호를 한 번 넣은 뒤, 홈 화면에 추가하면 앱처럼 열려요."),
                        done: false, button: nil, action: {}, enabled: true)
                HStack(alignment: .top, spacing: 20) {
                    QRBox(text: "https://" + m.host, caption: m.host)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(L("Entry code (once per new device)", "입장 번호 (새 기기에서 한 번)")).font(.system(size: 12)).foregroundColor(.secondary)
                        Text(m.code).font(.system(size: 22, weight: .bold, design: .monospaced)).textSelection(.enabled)
                        Text(L("iPhone: Share → Add to Home Screen\nAndroid: tap Install on the page (or ⋮ → Add to Home screen)",
                               "아이폰: 공유 → 홈 화면에 추가\n안드로이드: 화면의 '설치' 누르기 (또는 ⋮ → 홈 화면에 추가)"))
                            .font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            if !m.busy.isEmpty { HStack { ProgressView().controlSize(.small); Text(m.busy).font(.system(size: 12)).foregroundColor(.secondary) } }
            LogBox()
        }
        .padding(22).frame(width: 520)
        .task { await m.refresh() }
    }
}

// MARK: - settings (⌘,)

struct SettingsView: View {
    @EnvironmentObject var m: Model
    @Environment(\.openWindow) var openWindow
    @AppStorage("hideNotifyText") var hideNotifyText = false
    @State private var ask: Bool? = nil     // true = switch, false = sign out (asks first: the crew stops mid-work)
    @State private var customLook = false   // ui/style.css exists (staff-made look)
    var body: some View {
        TabView {
            Form {
                Section(L("Look", "화면")) {
                    LabeledContent(L("Theme", "테마")) {
                        Button(L("Change theme…", "테마 바꾸기…")) {
                            openWindow(id: "main"); NSApp.activate(ignoringOtherApps: true)
                            NotificationCenter.default.post(name: .crewersOpenTheme, object: nil)
                        }.disabled(!m.ready)
                    }
                    Text(L("KakaoTalk, WhatsApp, Discord, Slack, LINE or Telegram style, colours and background.",
                           "카카오톡·왓츠앱·디스코드·슬랙·라인·텔레그램 스타일, 색, 배경을 골라요.")).font(.caption).foregroundColor(.secondary)
                    Text(L("Or ask your staff in a chat: \"make it look like Instagram DMs\", \"give Tori red hair\".",
                           "또는 대화에서 직원에게 말해요: \"인스타 DM처럼 바꿔 줘\", \"토리 머리 빨갛게\".")).font(.caption).foregroundColor(.secondary)
                    if customLook {
                        Button(L("Turn off the custom look", "꾸민 모양 끄기")) {
                            let f = CK + "/work/ui/style.css"
                            let df = DateFormatter(); df.dateFormat = "MMdd-HHmmss"
                            try? FileManager.default.moveItem(atPath: f, toPath: CK + "/work/ui/style-off-" + df.string(from: Date()) + ".css")
                            customLook = FileManager.default.fileExists(atPath: f)
                        }
                    }
                }
                Section(L("App", "앱")) {
                    Toggle(L("Open at login", "로그인할 때 열기"), isOn: Binding(get: { m.openAtLogin }, set: { m.setOpenAtLogin($0) }))
                    Toggle(L("Hide message text in notifications", "알림에 내용 숨기기"), isOn: $hideNotifyText)
                    LabeledContent(L("Version", "버전")) {
                        HStack {
                            Text(m.appVersion).monospacedDigit()
                            if m.updateBuild > 0 { Button(L("Update", "업데이트")) { m.applyUpdate() }.disabled(!m.updating.isEmpty) }
                            else if !m.updateURL.isEmpty { Button(L("Check now", "지금 확인")) { Task { await m.checkUpdate() } } }
                        }
                    }
                    if !m.updating.isEmpty { Text(m.updating).font(.caption).foregroundColor(.secondary) }
                }
            }
            .formStyle(.grouped)
            .onAppear { customLook = FileManager.default.fileExists(atPath: CK + "/work/ui/style.css") }
            .tabItem { Label(L("General", "일반"), systemImage: "gearshape") }

            Form {
                Section(L("Claude account for your crew", "직원들이 쓰는 Claude 계정")) {
                    LabeledContent(L("Signed in as", "로그인한 계정")) {
                        Text(m.signedIn ? (m.account.isEmpty ? L("Signed in", "로그인됨") : m.account) : L("Not signed in", "로그인 안 됨"))
                            .foregroundColor(m.signedIn ? .primary : .secondary).textSelection(.enabled)
                    }
                    if !m.plan.isEmpty { LabeledContent(L("Plan", "요금제")) { Text(m.plan) } }
                    Text(L("This sign-in is only for the agents and is kept apart from your usual Claude settings.",
                           "이 로그인은 AI 직원 전용이에요. 평소 쓰는 Claude 설정과 따로예요.")).font(.caption).foregroundColor(.secondary)
                    HStack {
                        if m.signedIn {
                            Button(L("Switch account…", "다른 계정으로 바꾸기…")) { ask = true }
                            Button(L("Sign out", "로그아웃")) { ask = false }
                        } else {
                            Button(L("Sign in…", "로그인…")) { m.signIn() }.disabled(!m.hasClaude)
                        }
                    }.disabled(!m.busy.isEmpty)
                    if !m.busy.isEmpty { HStack { ProgressView().controlSize(.small); Text(m.busy).font(.caption).foregroundColor(.secondary) } }
                }
            }
            .formStyle(.grouped)
            .tabItem { Label(L("Account", "계정"), systemImage: "person.crop.circle") }
            .confirmationDialog(ask == true ? L("Switch the crew's Claude account?", "직원들의 Claude 계정을 바꿀까요?") : L("Sign the crew out of Claude?", "직원들을 Claude에서 로그아웃할까요?"),
                                isPresented: Binding(get: { ask != nil }, set: { if !$0 { ask = nil } })) {
                Button(ask == true ? L("Switch", "바꾸기") : L("Sign out", "로그아웃"), role: .destructive) { if let a = ask { m.switchAccount(signInAgain: a) }; ask = nil }
                Button(L("Cancel", "취소"), role: .cancel) { ask = nil }
            } message: {
                Text(L("Any work your staff are doing stops right away.", "직원들이 하던 일이 바로 멈춰요."))
            }

            ScrollView { PhoneView() }
                .tabItem { Label(L("Phone", "폰"), systemImage: "iphone") }
        }
        .frame(width: 560, height: 620)
        .task { await m.refresh() }
    }
}

// MARK: - app

/// Menu bar symbol: MenuBarIcon.png inside the app (black template image, follows light/dark menu bar). Falls back to a system symbol in dev runs.
@ViewBuilder func menuBarIcon() -> some View {
    if let img = Bundle.main.image(forResource: "MenuBarIcon") {
        let _ = { img.isTemplate = true; img.size = NSSize(width: 18, height: 18) }()
        Image(nsImage: img)
    } else {
        Image(systemName: "bubble.left.and.bubble.right.fill")
    }
}

@main
struct CrewersApp: App {
    @StateObject var m = Model()
    init() {   // build checks without screen recording: `crewers --snapshot out.png [setup|phone|chat]` writes a PNG and quits
        let a = CommandLine.arguments
        if !a.contains("--snapshot") { Notifier.shared.start() }
        if let i = a.firstIndex(of: "--snapshot"), i + 1 < a.count {
            let path = a[i + 1], what = i + 2 < a.count ? a[i + 2] : "setup"
            MainActor.assumeIsolated {
                let m = Model()
                func wait(_ body: @escaping () async -> Void) {
                    let sem = DispatchSemaphore(value: 0)
                    Task { await body(); sem.signal() }
                    while sem.wait(timeout: .now()) == .timedOut { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
                }
                func save(_ img: NSImage?) {
                    if let img = img, let t = img.tiffRepresentation, let b = NSBitmapImageRep(data: t), let png = b.representation(using: .png, properties: [:]) {
                        try? png.write(to: URL(fileURLWithPath: path))
                    }
                }
                wait { await m.refresh() }
                if what == "chat" {   // the chat as the window shows it (web content only, no title bar)
                    let v = WKWebView(frame: NSRect(x: 0, y: 0, width: 1100, height: 720))
                    let win = NSWindow(contentRect: v.frame, styleMask: [.borderless], backing: .buffered, defer: false)
                    win.contentView = v; win.setFrameOrigin(NSPoint(x: -5000, y: -5000)); win.orderBack(nil)
                    var shot: NSImage?
                    wait {
                        guard let u = await m.chatURL() else { return }
                        v.load(URLRequest(url: u))
                        for _ in 0..<50 where v.isLoading { try? await Task.sleep(nanoseconds: 200_000_000) }
                        try? await Task.sleep(nanoseconds: 2_500_000_000)
                        shot = try? await v.takeSnapshot(configuration: nil)
                    }
                    save(shot)
                } else {
                    let content: AnyView = what == "phone" ? AnyView(PhoneView().environmentObject(m)) : AnyView(SetupView().environmentObject(m))
                    let r = ImageRenderer(content: content.background(Color(nsColor: .windowBackgroundColor)))
                    r.scale = 2
                    save(r.nsImage)
                }
            }
            exit(0)
        }
    }
    @Environment(\.openWindow) var openWindow
    @AppStorage("hideNotifyText") var hideNotifyText = false
    var body: some Scene {
        Window("Crewers", id: "main") { MainView().environmentObject(m) }
            .defaultSize(width: 1100, height: 760)
            .commands {
                CommandGroup(after: .toolbar) {
                    Button(L("Reload", "새로고침")) { NotificationCenter.default.post(name: .crewersReload, object: nil) }.keyboardShortcut("r")
                }
                CommandGroup(after: .windowArrangement) {
                    Button(L("Use on your phone…", "폰에서도 쓰기…")) { openWindow(id: "phone") }
                }
                CommandGroup(after: .appSettings) {
                    Toggle(L("Hide message text in notifications", "알림에 내용 숨기기"), isOn: $hideNotifyText)
                }
            }
        Settings { SettingsView().environmentObject(m) }
        Window(L("Use it on your phone", "폰에서도 쓰기"), id: "phone") { PhoneView().environmentObject(m) }
            .windowResizability(.contentSize)
        MenuBarExtra {
            Button(L("Open Crewers", "Crewers 열기")) { openWindow(id: "main"); NSApp.activate(ignoringOtherApps: true) }
            if m.updateBuild > 0 { Button(L("Update Crewers", "Crewers 업데이트")) { m.applyUpdate() }.disabled(!m.updating.isEmpty) }
            Button(L("Use on your phone…", "폰에서도 쓰기…")) { openWindow(id: "phone"); NSApp.activate(ignoringOtherApps: true) }.disabled(!m.ready)
            SettingsLink { Text(L("Settings…", "설정…")) }
            Divider()
            Button(L("Start", "켜기")) { m.start() }.disabled(!m.installed)
            Button(L("Stop", "끄기")) { m.stop() }.disabled(!m.installed)
            Toggle(L("Open at login", "로그인할 때 열기"), isOn: Binding(get: { m.openAtLogin }, set: { m.setOpenAtLogin($0) }))
            Toggle(L("Hide message text in notifications", "알림에 내용 숨기기"), isOn: $hideNotifyText)
            Divider()
            Button(L("Quit", "종료")) { NSApp.terminate(nil) }.keyboardShortcut("q")
        } label: {
            menuBarIcon()
        }
    }
}
