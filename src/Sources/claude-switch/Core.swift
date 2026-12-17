import Foundation

// MARK: - Managed environment keys

let ENV_BASE = "ANTHROPIC_BASE_URL"
let ENV_TOKEN = "ANTHROPIC_AUTH_TOKEN"
let ENV_MODEL = "ANTHROPIC_MODEL"
let ENV_SMALL = "ANTHROPIC_SMALL_FAST_MODEL"
let ENV_SONNET = "ANTHROPIC_DEFAULT_SONNET_MODEL"
let ENV_OPUS = "ANTHROPIC_DEFAULT_OPUS_MODEL"
let ENV_HAIKU = "ANTHROPIC_DEFAULT_HAIKU_MODEL"
let ENV_ATTR = "CLAUDE_CODE_ATTRIBUTION_HEADER"
let ENV_APIKEY = "ANTHROPIC_API_KEY"
// Context-window truth. Claude Code 2.1.325 guesses a window for a model it does
// not know (any local model id) and then enforces that guess, so the profile must
// state the real one. MAX_CONTEXT_TOKENS = the model's real n_ctx;
// AUTO_COMPACT_WINDOW = the hard form of autoCompactWindow (wins over /autocompact).
let ENV_MAXCTX = "CLAUDE_CODE_MAX_CONTEXT_TOKENS"
let ENV_ACWINDOW = "CLAUDE_CODE_AUTO_COMPACT_WINDOW"

/// Every `env` key a session profile sets; `sessionProfileEnv` writes "" for the ones a kind leaves
/// out. A claude-switch before card k45 wrote them to settings.json too (`GlobalLeftovers`).
let MANAGED_KEYS = [ENV_BASE, ENV_TOKEN, ENV_MODEL, ENV_SMALL, ENV_SONNET,
                    ENV_OPUS, ENV_HAIKU, ENV_ATTR, ENV_APIKEY, ENV_MAXCTX, ENV_ACWINDOW]

// MARK: - Model types

/// The case order is the order `list` prints and every kind list of the CLI follows.
enum BackendKind: String, Codable, CaseIterable {
    case official, console, hybrid, lmstudio, strata, omlx, custom, unknown

    /// Every kind a command can name. `unknown` stands only for a stored value claude-switch cannot read.
    static let named: [BackendKind] = allCases.filter { $0 != .unknown }
    /// Kinds reached through a discovered server (`backendFor`): every named kind but `official`.
    static let discovered: [BackendKind] = named.filter { $0 != .official }
    /// Kinds that can serve from this Mac (`isLocalKind` with a loopback base): the `local` group's.
    static let local: [BackendKind] = named.filter { isLocalKind($0, base: "http://127.0.0.1") }
}

struct ModelInfo {
    var id: String
    var aliases: [String] = []
    var ctx: Int?
    /// oMLX /v1/models/status only (docs/04 4.5.2); nil for the other backends.
    var loaded: Bool? = nil
    var maxOutputTokens: Int? = nil
    /// `estimated_size`: the model's size on disk.
    var diskBytes: Int64? = nil
    /// `actual_size`: memory the loaded model takes now.
    var residentBytes: Int64? = nil
}

struct Backend {
    var kind: BackendKind
    var title: String
    var present = false   // app / instance data found
    var serving = false   // endpoint answers /v1/models
    var base: String?
    var token: String?
    var model: String?    // preferred/default model id
    var models: [ModelInfo] = []
    var notes: [String] = []
}

/// A backend kind with the model and base URL a session on it uses; nil for an unknown value.
struct BackendSelection {
    var kind: BackendKind = .official
    var model: String?
    var base: String?
}

struct StatusInfo {
    /// What `claude-switch run` starts (`selectedBackend`).
    var selected = BackendSelection()
    /// What `claude` without options uses (`globalSelection`).
    var current = BackendSelection()
    var leftovers = GlobalLeftovers()
    var backends: [Backend] = []
    var gatheredAt = Date()
}

// MARK: - Paths

enum Paths {
    static let home = NSHomeDirectory()
    // Claude Code honors CLAUDE_CONFIG_DIR; follow the same rule so tests can isolate.
    static let configDirOverride = ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"]
    static var claudeDir: String { configDirOverride ?? home + "/.claude" }
    static var claudeJson: String {
        if let override = configDirOverride { return override + "/.claude.json" }
        return home + "/.claude.json"
    }
    static var settings: String { claudeDir + "/settings.json" }
    static let appSupportOverride = ProcessInfo.processInfo.environment["CLAUDE_SWITCH_APPSUPPORT_DIR"]
    static var appSupport: String { appSupportOverride ?? home + "/Library/Application Support/ClaudeAPISwitch" }
    /// Session profile and connection files of `tool` (docs/02 "Where claude-switch writes").
    /// claude-switch owns this folder; ~/.claude/profiles is the user's and is never read or written.
    /// A tool that fixes the location itself is the exception: Codex reads only
    /// `$CODEX_HOME/<name>.config.toml` (`codexProfilePath`).
    static func profileDir(_ tool: SessionTool) -> String { appSupport + "/profiles/" + tool.rawValue }
    static var backups: String { appSupport + "/backups" }
    static var configFile: String { appSupport + "/config.json" }
    static var logFile: String { appSupport + "/switch.jsonl" }
    // Strata owns its instance files; CLAUDE_SWITCH_STRATA_INSTANCES points a run at a folder of copies.
    static let strataInstancesOverride = ProcessInfo.processInfo.environment["CLAUDE_SWITCH_STRATA_INSTANCES"]
    static var strataInstances: String { strataInstancesOverride ?? home + "/.strata/data/native-instances" }
    static let lmServerConfig = home + "/.lmstudio/.internal/http-server-config.json"
    static let lmsBin = home + "/.lmstudio/bin/lms"
    // oMLX owns its own files; CLAUDE_SWITCH_OMLX_HOME points a run at a copy of them.
    static let omlxHomeOverride = ProcessInfo.processInfo.environment["CLAUDE_SWITCH_OMLX_HOME"]
    static var omlxHome: String { omlxHomeOverride ?? home + "/.omlx" }
    static var omlxSettings: String { omlxHome + "/settings.json" }
    static let omlxApp = "/Applications/oMLX.app"
    // Codex reads CODEX_HOME (default ~/.codex); claude-switch writes its profiles where Codex looks.
    static let codexHomeOverride = ProcessInfo.processInfo.environment["CODEX_HOME"]
    static var codexHome: String { codexHomeOverride ?? home + "/.codex" }
    static let consoleBaseOverride = ProcessInfo.processInfo.environment["CLAUDE_SWITCH_CONSOLE_BASE"]
    static var consoleBase: String { consoleBaseOverride ?? "https://api.anthropic.com" }
    // A JSON object {"<service>": "<value>"} that stands in for the login Keychain (`KeychainItem`).
    static let keychainFileOverride = ProcessInfo.processInfo.environment["CLAUDE_SWITCH_KEYCHAIN_FILE"]
}

/// Every write into <AppSupport> comes through here first, so this is where that folder is
/// kept private (`restrictAppSupport`).
@discardableResult
func ensureDir(_ path: String) -> Bool {
    try? FileManager.default.createDirectory(atPath: path,
        withIntermediateDirectories: true, attributes: nil)
    let root = (Paths.appSupport as NSString).standardizingPath
    let dir = (path as NSString).standardizingPath
    if dir == root || dir.hasPrefix(root + "/") { restrictAppSupport() }
    return FileManager.default.fileExists(atPath: path)
}

/// <AppSupport> is claude-switch's own folder, and its files hold keys or copies of files that
/// hold keys: folders 0700, files 0600, which also repairs what an earlier build left at 0644.
/// Only the folders claude-switch writes, one level each, and only regular files: nothing else
/// under an overridden <AppSupport> is changed, and a symlink's target is left alone.
private func restrictAppSupport() {
    let fm = FileManager.default
    let profiles = Paths.appSupport + "/profiles"
    chmod(profiles, 0o700)
    for dir in [Paths.appSupport, Paths.backups, Paths.backups + "/mcp",
                Paths.profileDir(.claude)] {
        chmod(dir, 0o700)
        for name in (try? fm.contentsOfDirectory(atPath: dir)) ?? [] {
            let file = dir + "/" + name
            var st = stat()
            if lstat(file, &st) == 0, st.st_mode & S_IFMT == S_IFREG { chmod(file, 0o600) }
        }
    }
}

// MARK: - JSON helpers

func jsonRead(_ path: String) -> Any? {
    guard let data = FileManager.default.contents(atPath: path) else { return nil }
    return try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
}

/// Atomic write of a 0600 file: tmp in the same directory, mode set on the tmp, fsync, rename.
/// `mkstemp` creates the tmp 0600 and the mode is set before the first byte, so a file that
/// holds an API key is never readable by the rest of the account, and rename carries it over.
@discardableResult
func atomicWrite(_ path: String, _ data: Data) -> Bool {
    let dir = (path as NSString).deletingLastPathComponent
    ensureDir(dir)
    var template = Array((path + ".ccswitch.XXXXXX").utf8CString)
    let fd = template.withUnsafeMutableBufferPointer { mkstemp($0.baseAddress!) }
    if fd < 0 { return false }
    let tmp = template.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
    let fh = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    do {
        guard fchmod(fd, 0o600) == 0 else { throw POSIXError(.EPERM) }
        try fh.write(contentsOf: data)
        try fh.synchronize()
        try fh.close()
        // POSIX rename: atomic within the same directory, works if dest exists or not.
        if rename(tmp, path) == 0 { return true }
    } catch {}
    unlink(tmp)
    return false
}

@discardableResult
func jsonWrite(_ path: String, _ obj: Any) -> Bool {
    let opts: JSONSerialization.WritingOptions = [.prettyPrinted, .withoutEscapingSlashes, .sortedKeys]
    guard let data = try? JSONSerialization.data(withJSONObject: obj, options: opts) else { return false }
    return atomicWrite(path, data)
}

func fileMTime(_ path: String) -> Date? {
    guard let attrs = try? FileManager.default.attributesOfItem(atPath: path) else { return nil }
    return attrs[.modificationDate] as? Date
}

// MARK: - Process helper

struct ProcResult {
    var code: Int32 = -1
    var out: String = ""
    var err: String = ""
}

func runProcess(_ launch: String, _ args: [String], timeout: TimeInterval = 15) -> ProcResult {
    runCaptured(launch, args, input: nil, timeout: timeout)
}

func runProcessStdin(_ launch: String, _ args: [String], input: Data, timeout: TimeInterval = 5) -> ProcResult {
    runCaptured(launch, args, input: input, timeout: timeout)
}

/// stdout and stderr are read while the child runs: a child that writes more than the pipe
/// buffer blocks until someone reads, so reading after exit would run into the timeout.
private func runCaptured(_ launch: String, _ args: [String], input: Data?, timeout: TimeInterval) -> ProcResult {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: launch)
    p.arguments = args
    // Without input the child gets /dev/null: one that reads stdin to EOF (`codex exec`)
    // would hang on the caller's open pipe.
    let iPipe: Pipe? = input == nil ? nil : Pipe()
    p.standardInput = iPipe ?? FileHandle.nullDevice
    let oPipe = Pipe(), ePipe = Pipe()
    p.standardOutput = oPipe
    p.standardError = ePipe
    var res = ProcResult()
    let sem = DispatchSemaphore(value: 0)
    p.terminationHandler = { proc in
        res.code = proc.terminationStatus
        sem.signal()
    }
    do { try p.run() } catch { res.err = "\(error)"; return res }
    // Each reader and the writer have their own thread, so none waits for another.
    // `out` and `err` are read only after `readers.wait()`.
    var out = Data(), err = Data()
    let readers = DispatchGroup()
    DispatchQueue.global().async(group: readers) { out = oPipe.fileHandleForReading.readDataToEndOfFile() }
    DispatchQueue.global().async(group: readers) { err = ePipe.fileHandleForReading.readDataToEndOfFile() }
    if let input, let iPipe {
        DispatchQueue.global().async {
            try? iPipe.fileHandleForWriting.write(contentsOf: input)
            try? iPipe.fileHandleForWriting.close()
        }
    }
    if sem.wait(timeout: .now() + timeout) == .timedOut {
        p.terminationHandler = nil
        p.interrupt(); p.terminate()
        res.err = "timeout"
        return res
    }
    readers.wait()
    res.out = String(data: out, encoding: .utf8) ?? ""
    res.err = String(data: err, encoding: .utf8) ?? ""
    return res
}

// MARK: - Keychain (keys and tokens claude-switch stores; never written to a profile or config.json)

/// The generic password items of the login Keychain claude-switch keeps, one per stored secret:
/// service = the raw value, account = the user name. `CLAUDE_SWITCH_KEYCHAIN_FILE` replaces the
/// Keychain with one JSON file keyed by the same service names (`Paths.keychainFileOverride`).
enum KeychainItem: String {
    case console = "ClaudeAPISwitch.console"     // Console API key (`console set`)
    case custom = "ClaudeAPISwitch.custom"       // custom endpoint key (`custom set --token`)
    case lmstudio = "ClaudeAPISwitch.lmstudio"   // LM Studio API token

    /// The lines the CLI and the menu report when a write or a delete of this item fails.
    var writeFailure: String { "cannot store the token in the Keychain (\(rawValue))" }
    var deleteFailure: String { "cannot remove the token from the Keychain (\(rawValue))" }
}

private func readKeychainFile(_ path: String) -> [String: String] {
    (jsonRead(path) as? [String: Any])?.compactMapValues { $0 as? String } ?? [:]
}

/// Writes the stand-in file; an empty object removes it, as deleting the last item empties the Keychain.
private func writeKeychainFile(_ path: String, _ items: [String: String]) -> Bool {
    guard !items.isEmpty else {
        try? FileManager.default.removeItem(atPath: path)
        return !FileManager.default.fileExists(atPath: path)
    }
    guard let data = try? JSONSerialization.data(withJSONObject: items, options: [.sortedKeys]) else { return false }
    return atomicWrite(path, data)
}

func readKeychainKey(_ item: KeychainItem) -> String? {
    let s: String?
    if let f = Paths.keychainFileOverride {
        s = readKeychainFile(f)[item.rawValue]
    } else {
        var r = runProcess("/usr/bin/security",
            ["find-generic-password", "-a", NSUserName(), "-s", item.rawValue, "-w"], timeout: 5)
        if r.code != 0 {
            r = runProcess("/usr/bin/security", ["find-generic-password", "-s", item.rawValue, "-w"], timeout: 5)
        }
        s = r.code == 0 ? r.out : nil
    }
    guard let v = s?.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty else { return nil }
    return v
}

/// Pipe add-generic-password through `security -i` stdin so the key never appears in `ps` argv.
func writeKeychainKey(_ item: KeychainItem, _ rawKey: String) -> Bool {
    let key = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !key.isEmpty else { return false }
    if let f = Paths.keychainFileOverride {
        var items = readKeychainFile(f)
        items[item.rawValue] = key
        return writeKeychainFile(f, items)
    }
    func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }
    let cmd = "add-generic-password -U -a \"\(esc(NSUserName()))\" -s \"\(esc(item.rawValue))\" -w \"\(esc(key))\"\n"
    guard let input = cmd.data(using: .utf8) else { return false }
    let r = runProcessStdin("/usr/bin/security", ["-i"], input: input, timeout: 5)
    return r.code == 0
}

/// True when the item is gone afterwards, also when there was none.
@discardableResult
func deleteKeychainKey(_ item: KeychainItem) -> Bool {
    if let f = Paths.keychainFileOverride {
        var items = readKeychainFile(f)
        guard items.removeValue(forKey: item.rawValue) != nil else { return true }
        return writeKeychainFile(f, items)
    }
    for args in [["-a", NSUserName(), "-s", item.rawValue], ["-s", item.rawValue]] {
        _ = runProcess("/usr/bin/security", ["delete-generic-password"] + args, timeout: 5)
    }
    return readKeychainKey(item) == nil
}

// MARK: - shell helper with stdin (for chaining the user's own status line)

func runShell(_ cmd: String, input: Data, timeout: TimeInterval = 3) -> ProcResult {
    runProcessStdin("/bin/sh", ["-c", cmd], input: input, timeout: timeout)
}

// MARK: - Logging (secrets masked)

func maskSecret(_ s: String) -> String {
    if s.count <= 8 { return "****" }
    return String(s.prefix(4)) + "…" + String(s.suffix(4))
}

func logEvent(_ event: String, _ fields: [String: Any] = [:]) {
    ensureDir(Paths.appSupport)
    var rec: [String: Any] = [
        "ts": ISO8601DateFormatter().string(from: Date()),
        "event": event
    ]
    for (k, v) in fields {
        if k.lowercased().contains("token") || k.lowercased().contains("key") || k == "api_key",
           let s = v as? String {
            rec[k] = maskSecret(s)
        } else {
            rec[k] = v
        }
    }
    guard let line = try? JSONSerialization.data(withJSONObject: rec, options: []) else { return }
    var payload = line
    payload.append(Data("\n".utf8))
    let fd = open(Paths.logFile, O_WRONLY | O_APPEND | O_CREAT, 0o600)
    if fd < 0 { return }
    let fh = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    try? fh.write(contentsOf: payload)
    try? fh.close()
}

// MARK: - Localization

private let kLang: String = {
    if let o = Store.load().language, o == "en" || o == "ko" { return o }
    return Locale.current.language.languageCode?.identifier == "ko" ? "ko" : "en"
}()

func T(_ key: String) -> String {
    let pair = STRINGS[key] ?? (key, key)
    return kLang == "ko" ? pair.1 : pair.0
}

let STRINGS: [String: (String, String)] = [
    "app.name": ("Claude API Switch", "Claude API 스위치"),
    "menu.current": ("Selected", "선택"),
    "menu.switch": ("Switch", "전환"),
    "menu.official": ("Official Claude API", "공식 Claude API (구독)"),
    "menu.console": ("Console API Credit", "콘솔 API 크레딧"),
    "menu.console.full": ("Full session (Paid credit · claude -p)", "전체 세션 사용 (유료 잔액 · claude -p)"),
    "menu.hybrid": ("Hybrid (OAuth + Console MCP)", "하이브리드 (구독 + 콘솔 MCP)"),
    "menu.console.models.full": ("Model (Full / cc-ask)", "모델 · 전체 / cc-ask"),
    "menu.console.models.hybrid": ("Model (Hybrid MCP)", "모델 · 하이브리드 MCP"),
    "menu.console.askcopy": ("Copy single-shot session ask (cc-ask)", "특정 세션 단발 질문 복사 (cc-ask)"),
    "menu.console.ask.oneshot": ("Standalone one-shot: cc-ask \"…\"", "독립 단발 질문: cc-ask \"…\""),
    "menu.console.ask.list": ("List session IDs: cc-ask -l", "세션 ID 목록 조회: cc-ask -l"),
    "menu.console.ask.tui": ("For open TUI (! cc-ask -s …)", "열린 대화창 내부용 (! cc-ask -s …)"),
    "menu.install.cli": ("Install CLI shortcuts (cc-ask)", "CLI 단축 명령 설치 (cc-ask)"),
    "menu.console.set": ("Set API key…", "API 키 설정…"),
    "menu.console.clear": ("Remove API key", "API 키 삭제"),
    "menu.local.group": ("Local Engines", "로컬 추론 엔진"),
    "menu.tools.group": ("Tools & History", "도구 · 기록"),
    "menu.custom.switch": ("Switch to", "전환:"),
    "menu.model.default": ("Default (auto tier)", "기본값 (자동 티어)"),
    "menu.lmstudio": ("LM Studio (Bionic)", "LM Studio (Bionic)"),
    "menu.strata": ("Strata", "Strata"),
    "menu.custom": ("Custom endpoint", "커스텀 엔드포인트"),
    "menu.omlx": ("oMLX", "oMLX"),
    "menu.omlx.copy.claude": ("Copy new-session command (Claude Code)", "새 세션 실행 명령 복사 (Claude Code)"),
    "menu.omlx.copy.codex": ("Copy new-session command (Codex)", "새 세션 실행 명령 복사 (Codex)"),
    "menu.omlx.codex.missing": ("codex is not installed", "codex 가 설치되어 있지 않습니다"),
    "menu.custom.set": ("Set custom endpoint…", "커스텀 엔드포인트 설정…"),
    "menu.custom.clear": ("Remove custom endpoint", "커스텀 엔드포인트 삭제"),
    "menu.models": ("Model", "모델"),
    "menu.server": ("Server", "서버"),
    "menu.lm.start": ("Start LM Studio server", "LM Studio 서버 시작"),
    "menu.lm.stop": ("Stop LM Studio server", "LM Studio 서버 중지"),
    "menu.lm.token.set": ("Set LM Studio token…", "LM Studio 토큰 설정…"),
    "menu.lm.token.clear": ("Remove LM Studio token", "LM Studio 토큰 지우기"),
    "dialog.lm.token.info": ("LM Studio API token, saved in macOS Keychain only:",
                             "LM Studio API 토큰 (macOS 키체인에만 저장):"),
    "dialog.lm.token.stored": ("A token is stored. A new one replaces it:",
                               "저장된 토큰이 있다. 새 토큰을 넣으면 바뀐다:"),
    "note.lm.token.empty": ("No token entered; nothing stored.", "토큰을 넣지 않아 저장하지 않았다."),
    "menu.strata.launch": ("Launch Strata app", "Strata 앱 실행"),
    "menu.refresh": ("Check status now", "지금 상태 점검"),
    "menu.newsession": ("Copy new-session command", "새 세션 실행 명령 복사"),
    "menu.open.settings": ("Open settings.json", "settings.json 열기"),
    "menu.open.log": ("Open log", "로그 열기"),
    "menu.autostart": ("Start at login", "로그인 시 자동 시작"),
    "menu.quit": ("Quit", "종료"),
    "state.serving": ("serving", "응답 중"),
    "state.down": ("stopped", "꺼짐"),
    "state.stored": ("stored", "저장됨"),
    "state.nokey": ("no key", "키 없음"),
    "state.unknown": ("unknown", "확인 필요"),
    "state.newsession": ("Applies to sessions started with claude-switch run",
                         "claude-switch run 으로 시작하는 세션에 적용됩니다"),
    "note.strata.down": ("Strata is not serving. Start the app and load a model.",
                         "Strata가 서빙 중이 아닙니다. 앱을 실행하고 모델을 불러오세요."),
    "note.omlx.down": ("oMLX does not answer GET /health.",
                       "oMLX 가 GET /health 에 응답하지 않습니다."),
    "note.omlx.nokey": ("No auth.api_key in the oMLX settings.json.",
                        "oMLX settings.json 에 auth.api_key 가 없습니다."),
    "note.omlx.nosettings": ("Cannot read the oMLX settings.json (missing, or not JSON).",
                             "oMLX settings.json 을 읽지 못했습니다(파일이 없거나 JSON 이 아닙니다)."),
    "note.lm.startfail": ("Could not start LM Studio server.", "LM Studio 서버를 시작하지 못했습니다."),
    "note.custom.down": ("Custom endpoint does not answer GET /v1/models.",
                         "커스텀 엔드포인트가 GET /v1/models 에 응답하지 않습니다."),
    "note.console.down": ("Console API key failed GET /v1/models check.",
                          "콘솔 API 키가 GET /v1/models 확인에 실패했습니다."),
    "note.console.nokey": ("No Console API key stored in Keychain.",
                           "키체인에 저장된 콘솔 API 키가 없습니다."),
    "menu.context": ("Context / compaction", "컨텍스트 · 컴팩션"),
    "menu.ctx.statusline": ("Resident token warning in session", "세션 내 상주 토큰 경고"),
    "menu.ctx.watch": ("Token load in menu bar", "메뉴바에 토큰 부하 표시"),
    "menu.ctx.rebuild": ("Rewrite session profiles now", "세션 프로파일 즉시 다시 쓰기"),
    "menu.ctx.autowin": ("Compact window by Claude Code (warn only)", "컴팩션 창은 Claude 기본 (경고만)"),
    "menu.ctx.sessions": ("Live token load", "실시간 토큰 부하"),
    "switch.ok": ("Selected", "선택 완료"),
    "switch.run": ("Start a session on it: claude-switch run", "이 백엔드로 세션 시작: claude-switch run"),
    "switch.first": ("`claude` without options still uses your own global settings, and a running session keeps its backend. To have `claude` use the selection, add to ~/.zshrc: alias claude='claude-switch run --'",
                     "옵션 없이 실행한 `claude` 는 계속 사용자의 전역 설정을 쓰고, 실행 중인 세션의 백엔드는 바뀌지 않습니다. `claude` 가 선택한 백엔드를 쓰게 하려면 ~/.zshrc 에 추가하세요: alias claude='claude-switch run --'"),
    "switch.official.leftover": ("settings.json still holds items of an older claude-switch, and an official session uses them. claude-switch status shows how to remove them",
                                 "settings.json 에 이전 판 claude-switch 의 항목이 남아 있고 공식 API 세션이 그 값을 씁니다. 지우는 방법: claude-switch status"),
    "switch.fail": ("Switch failed", "전환 실패"),
    "switch.omlx.nomodel": ("omlx: the model is not stored, its tiers are read from the oMLX settings.json. For one session: claude-switch run omlx -- --model",
                            "omlx: 모델을 저장하지 않고 티어를 oMLX settings.json 에서 읽습니다. 세션 하나에만 지정: claude-switch run omlx -- --model"),
    "leftover.title": ("Left in the global files by an older claude-switch; `claude` without options still uses them",
                       "이전 판 claude-switch 가 전역 파일에 남긴 항목. 옵션 없이 실행한 `claude` 는 계속 이 값을 씁니다"),
    "leftover.remove": ("To remove (claude-switch does not write these files):",
                        "지우는 방법(claude-switch 는 이 파일들을 쓰지 않습니다):"),
    "leftover.edit": ("delete the settings.json items above in", "위의 settings.json 항목을 지울 파일:"),
    "leftover.env": ("env items can be values you wrote yourself: keep those", "env 항목은 사용자가 직접 적은 값일 수 있습니다. 그런 값은 남기세요"),
    "leftover.helper": ("then set apiKeyHelper to your own command, kept as savedApiKeyHelper in",
                        "그다음 apiKeyHelper 에 원래 쓰던 명령을 다시 적으세요. savedApiKeyHelper 로 보관된 파일:"),
    "leftover.old": ("or, with the older claude-switch still installed: claude-switch switch official",
                     "또는 이전 판이 아직 설치되어 있으면 이전 판에서: claude-switch switch official"),
    "policy.nowindow": ("model window unknown: the backend reports no context length (n_ctx, loaded_context_length or max_context_length), so the real window cannot be stated",
                        "모델 컨텍스트 창 미확인: 백엔드가 컨텍스트 길이(n_ctx · loaded_context_length · max_context_length)를 알리지 않아 실제 창을 지정할 수 없음"),
    "policy.noresidency": ("engine residency not measured: the engine log needs a conversation-cache size line and two parked records whose token counts differ by more than 2000",
                           "엔진 상주량 미측정: 엔진 로그에 conversation cache 용량 줄과, 토큰 수가 2000 넘게 차이 나는 parked 기록 두 건이 필요함"),
    "policy.noresidency.omlx": ("engine residency not measured: it needs the memory ceiling of oMLX's /health and a `KV override` line in oMLX's server.log",
                                "엔진 상주량 미측정: oMLX 의 /health 메모리 상한과, oMLX 의 server.log 에 `KV override` 줄이 필요함"),
    "policy.noresidency.unmeasured": ("engine residency is not measured for this backend: claude-switch reads no engine residency here, so only the model window bounds the context",
                                      "이 백엔드의 엔진 상주량은 측정하지 않음: claude-switch 가 여기서는 엔진 상주량을 읽지 않으므로 모델 창만 컨텍스트를 제한함"),
    "policy.overbudget": ("resident KV budget exceeded:", "상주 KV 예산 초과:"),
    "policy.overslots": ("more sessions than parked conversation slots", "파킹 대화 슬롯보다 많은 세션"),
    "policy.windowoverslot": ("model window exceeds resident budget:", "모델 창이 상주 예산을 초과:"),
    "policy.evicted": ("conversations evicted since last check:", "최근 확인 후 대화 추방:"),
    "policy.coldre": ("cold re-read each", "매번 콜드 재읽기"),
    "policy.cache-full": ("parked conversations at the slot limit", "파킹 대화가 슬롯 한계"),
    "policy.compactoff": ("autoCompactEnabled=false: nothing bounds the session, it grows until prompt-too-long",
                          "autoCompactEnabled=false: 세션을 막는 장치가 없음, prompt-too-long까지 성장"),
    "policy.override": ("profile overrides settings.json autoCompactWindow:", "프로파일이 settings.json의 autoCompactWindow를 덮어씀:"),
    "policy.yourwindow": ("settings.json window", "settings.json 창"),
    "policy.omlx.capmoment": ("oMLX resident budget is one reading of GET /health: final_ceiling moves with the memory use of other apps",
                              "oMLX 상주 예산은 GET /health 한 번의 값: final_ceiling 은 다른 앱의 메모리 사용에 따라 바뀜"),
    "policy.omlx.avgprefill": ("oMLX prefill speed is avg_prefill_tps, an average over every request since server start",
                               "oMLX prefill 속도는 avg_prefill_tps, 서버 시작 뒤 모든 요청의 평균"),
    "policy.omlx.capassumed": ("oMLX KV budget is taken as final_ceiling - current_model_memory, an upper bound: oMLX throttles prefill at about 90% of final_ceiling, and its buffer pool and prefill buffers use the same memory",
                               "oMLX KV 예산은 final_ceiling - current_model_memory 로 계산한 상한: oMLX 는 final_ceiling 의 약 90% 에서 prefill 을 조이고, buffer pool 과 prefill 버퍼가 같은 메모리를 씀"),
    "ui.none": ("(none)", "(없음)"),
    "ui.ok": ("OK", "확인"),
    "ui.cancel": ("Cancel", "취소"),
    "ui.clipboard": ("Copied to clipboard:", "클립보드 복사:"),
    "ui.autostart.bundleOnly": ("supported only from a .app bundle", ".app 번들에서만 지원"),
    "dialog.base": ("Endpoint base URL (no /v1 suffix):", "엔드포인트 주소 (/v1 접미사 없이):"),
    "dialog.token": ("API key, optional:", "API 키 (선택):"),
    "dialog.console.info": ("API key (sk-ant-…) — saved in macOS Keychain only:",
                            "콘솔 API 키 (sk-ant-…) — macOS 키체인에만 안전하게 저장됩니다:"),
    "dialog.console.key": ("Console API key (sk-ant-…):", "콘솔 API 키 (sk-ant-…):"),
    "dialog.model": ("Model id, optional:", "모델 id (선택):"),
    "ask.nosessions": ("  (no Claude Code sessions found in this folder — try --all)",
                       "  (현재 폴더에 기록된 Claude Code 세션이 없습니다 — 전체 조회는 --all)"),
    "ask.recent": ("Recent sessions (pass short or full ID to -s):",
                   "최근 세션 목록 (-s 에 앞 8자리 또는 전체 ID 입력):"),
    "ask.usage": ("""
    usage: cc-ask [options] "<prompt>"   (alias for: claude-switch ask)

      -s, --session <id>   target a specific session ID or unique prefix (multi-session safe)
      -f, --fork           read session context without modifying its transcript (auto inside `!`)
      -c, --continue       explicitly continue most recent session in current directory
      -l, --list [-a]      list session IDs in current folder (-a / --all for all projects)
      -m, --model <id>     override model for this call (e.g. claude-opus-5-5)
      -y, --yolo           allow file edits & tool execution (--dangerously-skip-permissions)
      --persist            append to session transcript even when invoked inside `!`
      --json               emit structured JSON output
      --                   every word after it is the prompt, also one that starts with -
    """, """
    사용법: cc-ask [옵션] "<질문>"   (claude-switch ask 단축 명령)

      -s, --session <id>   특정 세션 ID 또는 고유 앞자리 지정 (멀티 세션 안전)
      -f, --fork           원본 세션 기록을 건드리지 않고 맥락만 복제해 질문 (`!` 내부에서는 자동 적용)
      -c, --continue       현재 폴더의 직전 세션에 명시적으로 이어서 질문
      -l, --list [-a]      현재 폴더 세션 ID 목록 조회 (-a / --all: 전체 프로젝트)
      -m, --model <id>     이번 호출 모델 지정 (예: claude-opus-5-5)
      -y, --yolo           파일 수정·명령 실행 권한 허용 (--dangerously-skip-permissions)
      --persist            열린 대화창(`!`) 내부에서도 세션 기록에 누적 저장 강제
      --json               JSON 형식으로 결과 출력
      --                   그 뒤의 모든 낱말이 질문이다(- 로 시작하는 낱말도)
    """),
    "cli.usage": ("""
    claude-switch: Claude Code API switch (menu bar app, CLI mode)

      status [--json]                  selected backend, backend of plain `claude`, detection
      list                             supported backends
      switch <kind> [--model id|auto] [--no-autostart]
                                       select the backend `run` starts
                                       ({kinds})
      run [<kind>] [-- claude args]    start claude on the selected backend, or on <kind>
      ask [-s <session-id>] "<prompt>" single-shot Console credit call (multi-session safe; alias: cc-ask)
      sessions [--all] [--limit N] [--json]
                                       list Claude Code session IDs for -s
      install-cli [--dir DIR]          install cc-ask & claude-switch into ~/.local/bin
      console set [--key K|--stdin] [--model id]
                                       store Console API key in macOS Keychain
      console show | console clear     print status / remove Console API key
      keychain-key                     (claude apiKeyHelper: print Keychain key)
      backend-key {local kinds} --for <base URL>
                                       (claude apiKeyHelper: print that backend's key, from its own file or the Keychain,
                                        only while that backend's address is <base URL>)
      mcp-server                       (claude stdio MCP server for hybrid mode)
      custom set --base URL [--token K] [--model id] [--title NAME]
                                       declare one Anthropic-compatible endpoint
      custom show | custom clear       print / remove the declared endpoint
      lmstudio token set [--token K|--stdin]
                                       store LM Studio's API token in macOS Keychain
      lmstudio token show | clear      say whether one is stored / remove it
      models <kind>                    detected models (n_ctx / max_input_tokens)
      check <kind>                     POST /v1/messages round trip
      profile <kind> [--model id] [--statusline|--no-statusline]
                                       write a session profile + print its command
      profile omlx [--tier opus|sonnet|haiku] [--opus id] [--sonnet id] [--haiku id]
                                       tiers from oMLX settings.json; flags apply to this profile only
      profile omlx --tool codex [--model id]
                                       write $CODEX_HOME/ccswitch-omlx.config.toml for `codex -p ccswitch-omlx`
      local status [--kind K] [--serving] [--json]
                                       local backends for agents (JSON schema_version 1)
      local command <kind> [--tool claude|codex] [--mode interactive|oneshot] [--format shell|json]
                                       write the session profile, print the command (starts nothing)
      local run <kind> [--tool claude|codex] [-p PROMPT|--stdin] [--cwd DIR] [-- tool args]
                                       write the profile and exec the tool (exit code is the tool's)
      local check <kind> [--tool api|claude|codex] [--model id] [--timeout S] [--json]
                                       one round trip; exits 0, 64, 66, 69, 72, 73, 76, 77
      policy [kind] [flags] [--json]   auto-compact window / resident budget
                                       (--window 120k|auto, --sessions N, --wait S, --hard/--soft)
      watch [--minutes N] [--json]     per-session context token load
      statusline                       (claude statusLine hook: stdin JSON -> one line)

    A usage error (unknown command or flag, a flag without its value, a kind the command does not
    take) exits 64 with one line on stderr; with --json (local command: --format json) stdout holds
    one JSON error document instead. A valued flag also takes --flag=value; a value that is one of
    the command's flag names goes only after =.
    """, """
    claude-switch: Claude Code API 스위치 (메뉴바 앱 CLI 모드)

      status [--json]                  선택한 백엔드, 옵션 없는 `claude` 의 백엔드, 감지 결과
      list                             지원 백엔드
      switch <kind> [--model id|auto] [--no-autostart]
                                       `run` 이 시작할 백엔드 선택
                                       ({kinds})
      run [<kind>] [-- claude 인자]    선택한 백엔드 또는 <kind> 로 claude 시작
      ask [-s <세션ID>] "<질문>"       특정 세션 단발 콘솔 크레딧 질문 (별칭: cc-ask)
      sessions [--all] [--limit N] [--json]
                                       세션 ID 목록 조회 (-s 지정용)
      install-cli [--dir DIR]          ~/.local/bin 에 cc-ask · claude-switch 설치
      console set [--key K|--stdin] [--model id]
                                       콘솔 API 키를 macOS 키체인에 저장
      console show | console clear     콘솔 API 키 상태 출력 / 삭제
      keychain-key                     (claude apiKeyHelper: 키체인 키 출력)
      backend-key {local kinds} --for <base URL>
                                       (claude apiKeyHelper: 그 백엔드의 키를 그 파일이나 키체인에서 출력.
                                        그 백엔드의 주소가 <base URL> 일 때만)
      mcp-server                       (하이브리드 모드용 stdio MCP 서버)
      custom set --base URL [--token K] [--model id] [--title NAME]
                                       Anthropic 호환 엔드포인트 하나 선언
      custom show | custom clear       선언된 엔드포인트 출력 / 삭제
      lmstudio token set [--token K|--stdin]
                                       LM Studio API 토큰을 macOS 키체인에 저장
      lmstudio token show | clear      저장 여부 출력 / 삭제
      models <kind>                    감지된 모델 목록 (컨텍스트 크기 포함)
      check <kind>                     POST /v1/messages 왕복 확인
      profile <kind> [--model id] [--statusline|--no-statusline]
                                       세션 프로파일 생성 + 명령 출력
      profile omlx [--tier opus|sonnet|haiku] [--opus id] [--sonnet id] [--haiku id]
                                       티어는 oMLX settings.json 에서 읽음, 플래그는 이 프로파일에만 적용
      profile omlx --tool codex [--model id]
                                       `codex -p ccswitch-omlx` 용 $CODEX_HOME/ccswitch-omlx.config.toml 생성
      local status [--kind K] [--serving] [--json]
                                       에이전트용 로컬 백엔드 보고 (JSON schema_version 1)
      local command <kind> [--tool claude|codex] [--mode interactive|oneshot] [--format shell|json]
                                       세션 프로필을 쓰고 시작 명령을 출력 (아무것도 시작하지 않음)
      local run <kind> [--tool claude|codex] [-p PROMPT|--stdin] [--cwd DIR] [-- 도구 인자]
                                       프로필을 쓰고 도구를 exec (종료 코드는 도구의 것)
      local check <kind> [--tool api|claude|codex] [--model id] [--timeout S] [--json]
                                       왕복 요청 한 번. 종료 코드 0, 64, 66, 69, 72, 73, 76, 77
      policy [kind] [flags] [--json]   auto-compact 창/상주 예산
                                       (--window 120k|auto, --sessions N, --wait S, --hard/--soft)
      watch [--minutes N] [--json]     세션별 컨텍스트 토큰 부하
      statusline                       (claude statusLine 훅: stdin JSON → 한 줄)

    사용법 오류(없는 명령·플래그, 값이 빠진 값 플래그, 그 명령이 받지 않는 kind)는 종료 코드 64 로
    끝나고 stderr 에 한 줄을 낸다. --json(local command 는 --format json)이면 대신 stdout 에 JSON
    오류 문서 하나를 낸다. 값 플래그는 --flag=value 로도 받는다. 그 명령의 플래그 이름과 같은 값은
    = 뒤에만 적는다.
    """),
]
