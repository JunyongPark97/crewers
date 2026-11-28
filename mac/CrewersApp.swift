// crewers.app — menu bar app that installs and runs crewers without terminal questions.
// The app carries a copy of this repo in Contents/Resources/crewers and runs its install.sh
// non-interactively; every step is a button in a small window.
import SwiftUI
import ServiceManagement

let KO = (Locale.preferredLanguages.first ?? "en").hasPrefix("ko")
func L(_ en: String, _ ko: String) -> String { KO ? ko : en }

let home = FileManager.default.homeDirectoryForCurrentUser.path
let CK = ProcessInfo.processInfo.environment["CREWERS_HOME"] ?? home + "/crewers"
let RES = (Bundle.main.resourcePath ?? ".") + "/crewers"
let PATHS = [home + "/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"]
let TS_APP = "/Applications/Tailscale.app/Contents/MacOS/Tailscale"

func which(_ name: String) -> String? {
    PATHS.map { $0 + "/" + name }.first { FileManager.default.isExecutableFile(atPath: $0) }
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
        pipe.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            if let s = String(data: d, encoding: .utf8), !s.isEmpty {
                s.split(separator: "\n").forEach { line in DispatchQueue.main.async { onLine(String(line)) } }
            }
        }
        p.terminationHandler = { pr in
            pipe.fileHandleForReading.readabilityHandler = nil
            cont.resume(returning: pr.terminationStatus)
        }
        do { try p.run() } catch { cont.resume(returning: -1) }
    }
}

@MainActor
final class Model: ObservableObject {
    @Published var hasClaude = false
    @Published var installed = false
    @Published var signedIn = false
    @Published var phoneOn = false
    @Published var hasTailscale = false
    @Published var busy = ""
    @Published var log: [String] = []
    @Published var openAtLogin = SMAppService.mainApp.status == .enabled

    var ready: Bool { hasClaude && installed && signedIn }
    var crewersCmd: String { CK + "/server/crewers" }

    func say(_ s: String) { log.append(s); if log.count > 400 { log.removeFirst(log.count - 400) } }

    func refresh() async {
        hasClaude = which("claude") != nil
        installed = FileManager.default.fileExists(atPath: CK + "/server/crewers-server")
            && FileManager.default.fileExists(atPath: home + "/Library/LaunchAgents/io.crewers.server.plist")
        phoneOn = FileManager.default.fileExists(atPath: CK + "/server/public-host")
        hasTailscale = which("tailscale") != nil || FileManager.default.isExecutableFile(atPath: TS_APP)
        if hasClaude && FileManager.default.fileExists(atPath: CK + "/.claude-home") {
            var out = ""
            await run(which("claude")!, ["auth", "status"], env: ["CLAUDE_CONFIG_DIR": CK + "/.claude-home"]) { out += $0 }
            signedIn = out.range(of: #""loggedIn":\s*true"#, options: .regularExpression) != nil
        } else { signedIn = false }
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
        await run("/bin/bash", [RES + "/install.sh"], env: ["CREWERS_SKIP_LOGIN": "1", "CREWERS_NO_OPEN": "1",
                                              "CREWERS_PHONE": phone ? "1" : "0", "CREWERS_HOME": CK])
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
        if !hasTailscale { NSWorkspace.shared.open(URL(string: "https://tailscale.com/download/mac")!); return }
        step(L("Turning on phone access…", "폰 접속 켜는 중…")) {
            if !self.phoneOn, await self.installer(phone: true) != 0 { self.say(L("Phone setup failed — is Tailscale signed in?", "폰 접속 실패 — Tailscale에 로그인돼 있나요?")); return }
            await self.run(self.crewersCmd, ["phone"])
        }
    }

    func open() { Task { await run(crewersCmd, ["open"]) } }
    func stop() { Task { await run(crewersCmd, ["stop"]); await refresh() } }
    func start() { Task { await run(crewersCmd, ["start"]); await refresh() } }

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

struct SetupView: View {
    @EnvironmentObject var m: Model
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("crewers").font(.system(size: 26, weight: .bold))
            Text(L("Chat with your AI agents in a messenger-style app.", "메신저 같은 화면으로 AI 에이전트와 대화해요."))
                .font(.system(size: 13)).foregroundColor(.secondary)
            StepRow(n: 1, title: "Claude Code", detail: m.hasClaude ? L("Found on this Mac.", "이 맥에 있어요.") : L("Needed to run your agents.", "에이전트를 돌리는 데 필요해요."),
                    done: m.hasClaude, button: L("Install", "설치"), action: m.installClaude, enabled: m.busy.isEmpty)
            StepRow(n: 2, title: L("Agents' sign-in", "AI 직원 로그인"),
                    detail: L("Your agents use their own Claude sign-in, kept apart from yours.", "AI 직원은 내 평소 Claude 설정과 따로 로그인해요."),
                    done: m.installed && m.signedIn, button: L("Sign in", "로그인"), action: m.signIn, enabled: m.busy.isEmpty && m.hasClaude)
            StepRow(n: 3, title: L("Use it on your phone (optional)", "폰에서도 쓰기 (선택)"),
                    detail: m.hasTailscale ? L("Shows a QR code. Only your Tailscale devices can open it.", "QR을 보여 줘요. 내 Tailscale 기기에서만 열려요.")
                                           : L("Install Tailscale on this Mac and your phone first (same account).", "먼저 맥과 폰에 Tailscale을 깔아요(같은 계정)."),
                    done: m.phoneOn, button: m.hasTailscale ? L("Turn on", "켜기") : L("Get Tailscale", "Tailscale 받기"), action: m.phone, enabled: m.busy.isEmpty && m.ready)
            HStack {
                if !m.busy.isEmpty { ProgressView().controlSize(.small); Text(m.busy).font(.system(size: 12)).foregroundColor(.secondary) }
                Spacer()
                Button(L("Open crewers", "crewers 열기"), action: m.open).keyboardShortcut(.defaultAction).disabled(!m.ready || !m.busy.isEmpty)
            }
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
        .padding(22).frame(width: 480)
        .task { await m.refresh() }
    }
}

@main
struct CrewersApp: App {
    @StateObject var m = Model()
    init() {   // build check: `crewers --snapshot out.png` renders the setup window to a file and quits (no screen recording needed)
        let a = CommandLine.arguments
        if let i = a.firstIndex(of: "--snapshot"), i + 1 < a.count {
            let path = a[i + 1]
            MainActor.assumeIsolated {
                let m = Model()
                let sem = DispatchSemaphore(value: 0)
                Task { await m.refresh(); sem.signal() }
                while sem.wait(timeout: .now()) == .timedOut { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
                let r = ImageRenderer(content: SetupView().environmentObject(m).background(Color(nsColor: .windowBackgroundColor)))
                r.scale = 2
                if let img = r.nsImage, let t = img.tiffRepresentation, let b = NSBitmapImageRep(data: t), let png = b.representation(using: .png, properties: [:]) {
                    try? png.write(to: URL(fileURLWithPath: path))
                }
            }
            exit(0)
        }
    }
    @Environment(\.openWindow) var openWindow
    var body: some Scene {
        Window("crewers", id: "setup") { SetupView().environmentObject(m) }
            .windowResizability(.contentSize)
        MenuBarExtra("crewers", systemImage: "bubble.left.and.bubble.right.fill") {
            Button(L("Open crewers", "crewers 열기")) { m.open() }.disabled(!m.ready)
            Button(L("Phone QR", "폰 QR")) { m.phone() }.disabled(!m.ready)
            Divider()
            Button(L("Start", "켜기")) { m.start() }.disabled(!m.installed)
            Button(L("Stop", "끄기")) { m.stop() }.disabled(!m.installed)
            Button(L("Setup…", "설정…")) { openWindow(id: "setup"); NSApp.activate(ignoringOtherApps: true) }
            Toggle(L("Open at login", "로그인할 때 열기"), isOn: Binding(get: { m.openAtLogin }, set: { m.setOpenAtLogin($0) }))
            Divider()
            Button(L("Quit", "종료")) { NSApp.terminate(nil) }.keyboardShortcut("q")
        }
    }
}
