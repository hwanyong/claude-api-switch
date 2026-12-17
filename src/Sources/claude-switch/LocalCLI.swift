import Foundation

// MARK: - `local` command group (docs/04 4.5)
//
// Four subcommands for agents: `status`, `command`, `run`, `check`. Rules of 4.5.6: no prompt,
// one JSON document on stdout with `--json` / `--format json` (success and failure), text for a
// person on stderr, sorted keys, null for an unknown value, sysexits.h exit codes. No output
// holds a key (decision Q3).

private let LOCAL_SCHEMA_VERSION = 1
/// Kinds for which `isLocalKind` can be true (4.5.1).
private let LOCAL_KINDS: [BackendKind] = [.omlx, .lmstudio, .strata, .custom]
private let CHECK_PROMPT = "Reply with the single word OK."

private func exitCode(_ code: SessionFailure.Code) -> Int32 {
    switch code {
    case .usage: return 64            // EX_USAGE
    case .absent: return 66           // EX_NOINPUT
    case .notServing: return 69       // EX_UNAVAILABLE
    case .toolUnavailable: return 72  // EX_OSFILE
    case .cannotWrite: return 73      // EX_CANTCREAT
    case .roundTripFailed: return 76  // EX_PROTOCOL
    case .keyUnavailable: return 77   // EX_NOPERM
    }
}

// MARK: - arguments

struct LocalArgs {
    var positional: [String] = []
    var values: [String: String] = [:]
    var flags: Set<String> = []
    /// Everything after `--`, passed to the tool unchanged.
    var passthrough: [String] = []
}

/// Splits `args` by the subcommand's known flags. An unknown flag or a flag without its value
/// is a usage error (exit 64).
func parseLocalArgs(_ args: [String], valued: Set<String>,
                            flags: Set<String>) throws(SessionFailure) -> LocalArgs {
    var out = LocalArgs()
    var i = 0
    while i < args.count {
        let a = args[i]
        if a == "--" {
            out.passthrough = Array(args[(i + 1)...])
            return out
        }
        if valued.contains(a) {
            guard i + 1 < args.count else { throw SessionFailure(.usage, "\(a) needs a value") }
            out.values[a] = args[i + 1]
            i += 2
            continue
        }
        if flags.contains(a) {
            out.flags.insert(a)
            i += 1
            continue
        }
        if a.hasPrefix("-") {
            throw SessionFailure(.usage, "unknown flag: \(a)",
                                 candidates: (valued.union(flags)).sorted())
        }
        out.positional.append(a)
        i += 1
    }
    return out
}

/// The value of `flag`, which must be one of `allowed`; `fallback` when the flag is absent.
private func choice(_ a: LocalArgs, _ flag: String, _ allowed: [String],
                    fallback: String) throws(SessionFailure) -> String {
    let v = a.values[flag] ?? fallback
    guard allowed.contains(v) else {
        throw SessionFailure(.usage, "bad \(flag): \(v)", candidates: allowed)
    }
    return v
}

/// The `<kind>` argument: exactly one, one of the local kinds.
private func localKind(_ a: LocalArgs) throws(SessionFailure) -> BackendKind {
    let names = LOCAL_KINDS.map(\.rawValue)
    guard a.positional.count == 1 else {
        throw SessionFailure(.usage, "one <kind> is required", candidates: names)
    }
    guard let k = BackendKind(rawValue: a.positional[0]), LOCAL_KINDS.contains(k) else {
        throw SessionFailure(.usage, "unknown kind: \(a.positional[0])", candidates: names)
    }
    return k
}

// MARK: - output

/// A Swift optional as a JSON value: `NSNull` when nil (4.5.6: never "" or 0).
private func jv<T>(_ v: T?) -> Any {
    guard let v else { return NSNull() }
    return v
}

/// One JSON document on stdout, for the `local` group and `policy --json`.
func emitJSON(_ obj: [String: Any]) {
    guard let d = try? JSONSerialization.data(withJSONObject: obj,
            options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]) else { return }
    FileHandle.standardOutput.write(d)
    FileHandle.standardOutput.write(Data("\n".utf8))
}

private func printErr(_ s: String) {
    FileHandle.standardError.write(Data((s + "\n").utf8))
}

/// Reports `e` and returns its exit code. With `json` the failure document goes to stdout;
/// otherwise one line goes to stderr. `extra` adds keys to the document. `schemaVersion` is the
/// counter of the command's own document; `nil` is the `local` group's.
func fail(_ e: SessionFailure, command: String, json: Bool, schemaVersion: Int? = nil,
          extra: [String: Any] = [:]) -> Int32 {
    let code = exitCode(e.code)
    guard json else {
        printErr("claude-switch \(command): \(e.message)")
        if let c = e.candidates { printErr("  candidates: " + c.joined(separator: ", ")) }
        return code
    }
    var d = extra
    d["schema_version"] = schemaVersion ?? LOCAL_SCHEMA_VERSION
    d["command"] = command
    d["ok"] = false
    d["error"] = ["code": e.code.rawValue, "exit": Int(code), "message": e.message,
                  "candidates": jv(e.candidates)] as [String: Any]
    emitJSON(d)
    return code
}

/// One `/bin/sh` word. A word of flag characters (`-`, letters, digits, `_`, `=`, `.`, `,`, `:`)
/// stays bare; any other word, and every path, is single-quoted with `'` written as `'\''` (4.5.3).
/// `local command`'s shell line and the `apiKeyHelper` line (`apiKeyHelperLine`) use it.
func shellQuote(_ s: String) -> String {
    let bare = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_=.,:")
    if !s.isEmpty, !s.contains("/"), s.unicodeScalars.allSatisfy({ bare.contains($0) }) { return s }
    return "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
}

private func homeTilde(_ path: String) -> String {
    path.hasPrefix(Paths.home + "/") ? "~" + path.dropFirst(Paths.home.count) : path
}

// MARK: - tools (claude, codex, Codex desktop app)

private struct ToolInfo {
    var path: String?
    var version: String?
}

/// `name` on PATH, then in the folders an agent's shorter PATH may lack.
func findTool(_ name: String) -> String? {
    let fromEnv = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init)
    let extra = ["/opt/homebrew/bin", "/usr/local/bin", Paths.home + "/.local/bin"]
    for dir in fromEnv + extra where !dir.isEmpty {
        let p = dir + "/" + name
        if FileManager.default.isExecutableFile(atPath: p) { return p }
    }
    return nil
}

/// Path and `--version` of a command-line tool. The version is the first `N.N.N…` word.
private func toolInfo(_ name: String) -> ToolInfo {
    guard let p = findTool(name) else { return ToolInfo() }
    let r = runProcess(p, ["--version"], timeout: 5)
    let v = regexMatches(r.out, "(\\d+\\.\\d+\\.\\d+[^\\s]*)").first?.first
    return ToolInfo(path: p, version: v)
}

/// The Codex desktop app, from its bundle's Info.plist. Not installed on this Mac (4.4.4).
private func codexAppInfo() -> ToolInfo {
    for p in ["/Applications/Codex.app", Paths.home + "/Applications/Codex.app"]
    where FileManager.default.fileExists(atPath: p) {
        let plist = NSDictionary(contentsOfFile: p + "/Contents/Info.plist")
        return ToolInfo(path: p, version: plist?["CFBundleShortVersionString"] as? String)
    }
    return ToolInfo()
}

private func toolJSON(_ t: ToolInfo) -> [String: Any] {
    ["installed": t.path != nil, "path": jv(t.path), "version": jv(t.version)]
}

// MARK: - entry

func localMain(_ args: [String]) -> Int32 {
    let sub = args.first ?? ""
    let rest = Array(args.dropFirst())
    switch sub {
    case "status": return localStatus(rest)
    case "command": return localCommand(rest)
    case "run": return localRun(rest)
    case "check": return localCheck(rest)
    default:
        let json = args.contains("--json") || args.contains("json")
        return fail(SessionFailure(.usage, "unknown subcommand: \(sub)",
                                   candidates: ["status", "command", "run", "check"]),
                    command: "local", json: json)
    }
}

// MARK: - local status (4.5.2)

private func localStatus(_ args: [String]) -> Int32 {
    let cmd = "local status"
    let json = args.contains("--json")
    let a: LocalArgs
    do throws(SessionFailure) {
        a = try parseLocalArgs(args, valued: ["--kind"], flags: ["--serving", "--json"])
        guard a.positional.isEmpty, a.passthrough.isEmpty else {
            throw SessionFailure(.usage, "unexpected argument: \((a.positional + a.passthrough).joined(separator: " "))")
        }
    } catch let e {
        return fail(e, command: cmd, json: json)
    }
    let cfg = Store.load()
    var kinds: [BackendKind] = [.omlx, .lmstudio, .strata]
    if cfg.custom?.base.isEmpty == false { kinds.append(.custom) }
    if let k = a.values["--kind"] {
        guard let kind = BackendKind(rawValue: k), LOCAL_KINDS.contains(kind) else {
            return fail(SessionFailure(.usage, "unknown kind: \(k)", candidates: LOCAL_KINDS.map(\.rawValue)),
                        command: cmd, json: json)
        }
        guard kinds.contains(kind) else {
            return fail(SessionFailure(.absent, "\(k): not declared (custom set --base URL)"), command: cmd, json: json)
        }
        kinds = [kind]
    }
    let sources = kinds.map { discoverForSession($0) }
    let global = globalSelection(cfg: cfg, discovered: sources.map(\.backend))
    let selected = selectedBackend(cfg: cfg, discovered: sources.map(\.backend))
    var backends = sources.map(backendStatus)
    if a.flags.contains("--serving") {
        backends = backends.filter { ($0["serving"] as? Bool) == true }
    }
    let doc: [String: Any] = [
        "schema_version": LOCAL_SCHEMA_VERSION,
        "command": cmd,
        "generated_at": ISO8601DateFormatter().string(from: Date()),
        "claude_switch": ["exe": selfExe()],
        "selected": selectionJSON(selected),
        "global": selectionJSON(global),
        "tools": ["claude": toolJSON(toolInfo("claude")),
                  "codex": toolJSON(toolInfo("codex")),
                  "codex_app": toolJSON(codexAppInfo())],
        "backends": backends
    ]
    if json {
        emitJSON(doc)
    } else {
        printStatusText(doc)
    }
    return 0
}

/// `selected` and `global` of 4.5.2.
private func selectionJSON(_ s: BackendSelection) -> [String: Any] {
    ["kind": s.kind.rawValue,
     "base": jv(s.base.flatMap { $0.isEmpty ? nil : $0 }),
     "model": jv(s.model.flatMap { $0.isEmpty ? nil : $0 })]
}

/// One entry of `backends` (4.5.2). Requests beyond discovery: oMLX GET /api/status, and the
/// two empty-body route probes of every serving backend.
private func backendStatus(_ src: SessionBackend) -> [String: Any] {
    let b = src.backend
    let s = src.omlxSettings
    let key = src.requestKey
    var notes = b.notes
    var d: [String: Any] = [
        "kind": b.kind.rawValue, "title": b.title,
        "present": b.present, "serving": b.serving,
        "base": jv(b.base),
        "version": NSNull(), "tiers": NSNull(), "default_model": NSNull(),
        "memory": NSNull(), "load": NSNull(), "speed": NSNull()
    ]
    switch b.kind {
    case .omlx:
        d["auth"] = ["required": jv(s.map { $0.skipsKeyVerification != true }),
                     "source": homeTilde(Paths.omlxSettings) + " auth.api_key",
                     "available": key?.isEmpty == false] as [String: Any]
    case .strata:
        let insts = strataInstances()
        let has = insts.contains { !$0.apiKey.isEmpty }
        d["auth"] = ["required": has,
                     "source": homeTilde(Paths.strataInstances) + "/*.json api_key",
                     "available": has] as [String: Any]
    case .custom:
        let has = b.token?.isEmpty == false
        d["auth"] = ["required": has, "source": has ? "Keychain \(KeychainItem.custom.rawValue)" : NSNull(),
                     "available": true] as [String: Any]
    default:
        d["auth"] = ["required": false, "source": NSNull(), "available": true] as [String: Any]
    }

    var anthropic: Bool? = nil
    var responses: Bool? = nil
    if b.serving, let base = b.base {
        var mh = ["anthropic-version": "2023-06-01"]
        var rh: [String: String] = [:]
        if let k = key, !k.isEmpty {
            mh["x-api-key"] = k
            rh["Authorization"] = "Bearer \(k)"
        }
        anthropic = probeRoute(base + "/v1/messages", headers: mh)
        responses = probeRoute(base + "/v1/responses", headers: rh)
    }
    d["apis"] = ["anthropic_messages": jv(anthropic), "openai_responses": jv(responses)]

    func session(_ supported: Bool, _ reason: String?) -> [String: Any] {
        ["supported": supported, "reason": jv(reason)]
    }
    let down: String? = !b.present ? "absent" : (!b.serving ? "not serving" : nil)
    let claudeReason = down ?? (anthropic == false ? "no POST /v1/messages route" : nil)
    let codexReason = codexOffered(b.kind).map { _ in "not verified" }
        ?? down ?? (responses == false ? "no POST /v1/responses route" : nil)
    d["sessions"] = ["claude": session(claudeReason == nil, claudeReason),
                     "codex": session(codexReason == nil, codexReason)]

    d["models"] = b.models.map { m -> [String: Any] in
        ["id": m.id, "loaded": jv(m.loaded), "context_window": jv(m.ctx),
         "max_output_tokens": jv(m.maxOutputTokens), "disk_bytes": jv(m.diskBytes),
         "resident_bytes": jv(m.residentBytes)]
    }

    if b.kind == .omlx && b.serving, let base = b.base {
        do {
            let t = try resolveOMLXSessionModels(tier: .opus, model: nil, overrides: [:], backend: b, settings: s).tiers
            d["tiers"] = ["source": "omlx:claude_code", "opus": t.opus, "sonnet": t.sonnet, "haiku": t.haiku]
        } catch let e as OMLXModelFailure {
            notes.append(e.message)
        } catch {
            notes.append("\(error)")
        }
        let st = key.flatMap { $0.isEmpty ? nil : fetchOMLXServerStatus(base: base, token: $0) }
        if st == nil { notes.append("GET /api/status did not answer") }
        d["version"] = jv(st?.version)
        d["default_model"] = jv(st?.defaultModel)
        let kv = omlxKVBytesPerToken(logPath: Paths.omlxHome + "/logs/server.log")
        d["memory"] = ["ceiling_bytes": jv(st?.modelMemoryMaxBytes),
                       "ceiling_is_dynamic": jv(s?.customCeilingGB.map { $0 == 0 }),
                       "model_bytes": jv(st?.modelMemoryUsedBytes),
                       "kv_bytes_per_token": jv(kv.map { Int($0) }),
                       "kv_cache_bytes": NSNull()] as [String: Any]
        d["load"] = ["active_requests": jv(st?.activeRequests),
                     "waiting_requests": jv(st?.waitingRequests),
                     "max_concurrent_requests": jv(s?.maxConcurrentRequests)] as [String: Any]
        d["speed"] = ["avg_prefill_tps": jv(st?.avgPrefillTps),
                      "avg_generation_tps": jv(st?.avgGenerationTps)] as [String: Any]
    } else if b.serving {
        d["default_model"] = jv(b.model)
    }
    if b.kind == .strata && b.serving, let r = strataResidency() {
        d["memory"] = ["ceiling_bytes": NSNull(), "ceiling_is_dynamic": NSNull(), "model_bytes": NSNull(),
                       "kv_bytes_per_token": jv(r.bytesPerToken.map { Int($0) }),
                       "kv_cache_bytes": jv(r.capMib.map { Int64($0) * 1024 * 1024 })] as [String: Any]
        d["speed"] = ["avg_prefill_tps": jv(r.prefillTps), "avg_generation_tps": NSNull()] as [String: Any]
    }
    d["notes"] = notes
    return d
}

/// The status document as indented text for a person (no `--json`).
private func printStatusText(_ doc: [String: Any]) {
    func str(_ v: Any?) -> String {
        guard let v, !(v is NSNull) else { return "-" }
        return "\(v)"
    }
    for name in ["selected", "global"] {
        let s = doc[name] as? [String: Any] ?? [:]
        print("\(name): \(str(s["kind"])) · \(str(s["model"])) · \(str(s["base"]))")
    }
    for (name, v) in (doc["tools"] as? [String: Any] ?? [:]).sorted(by: { $0.key < $1.key }) {
        let t = v as? [String: Any] ?? [:]
        print("tool \(name): \(str(t["path"])) \(str(t["version"]))")
    }
    for b in doc["backends"] as? [[String: Any]] ?? [] {
        let state = (b["serving"] as? Bool) == true ? "serving" : ((b["present"] as? Bool) == true ? "stopped" : "absent")
        print("\(str(b["kind"])) \(state)  base \(str(b["base"]))  version \(str(b["version"]))")
        let sessions = b["sessions"] as? [String: [String: Any]] ?? [:]
        for tool in ["claude", "codex"] {
            let s = sessions[tool] ?? [:]
            let ok = (s["supported"] as? Bool) == true
            print("  session \(tool): " + (ok ? "supported" : "no (\(str(s["reason"])))"))
        }
        if let t = b["tiers"] as? [String: Any] {
            print("  tiers: opus \(str(t["opus"])) · sonnet \(str(t["sonnet"])) · haiku \(str(t["haiku"]))")
        }
        for m in b["models"] as? [[String: Any]] ?? [] {
            print("  model \(str(m["id"])) ctx \(str(m["context_window"])) loaded \(str(m["loaded"]))")
        }
        for n in b["notes"] as? [String] ?? [] { print("  note: \(n)") }
    }
}

// MARK: - local command (4.5.3) and local run (4.5.4)

private enum SessionMode: String {
    case interactive, oneshot
}

/// A written profile and the command that starts the session from it.
private struct PreparedCommand {
    let profile: SessionProfile
    let tool: SessionTool
    let mode: SessionMode
    /// Program and arguments, `--` arguments included; the prompt is not.
    let argv: [String]

    /// `argv` as one `/bin/sh` line: the `shell` of 4.5.3.
    var shell: String { argv.map(shellQuote).joined(separator: " ") }
}

private let SESSION_VALUED: Set<String> = ["--tool", "--tier", "--model", "--opus", "--sonnet", "--haiku"]

/// Shared by `local command`, `local run` and `local check --tool claude|codex`: the checks
/// that need no request first (kind, flags, tool installed and offered), then one discovery,
/// then the profile through `writeSessionProfile`, the function `profile <kind>` calls.
private func prepareCommand(kind: BackendKind, tool: SessionTool, mode: SessionMode, a: LocalArgs,
                            passthrough: [String]) throws(SessionFailure) -> PreparedCommand {
    var req = SessionRequest(kind: kind, tool: tool, model: a.values["--model"])
    let tierFlags = ["--tier", "--opus", "--sonnet", "--haiku"].filter { a.values[$0] != nil }
    if !tierFlags.isEmpty && (kind != .omlx || tool == .codex) {
        throw SessionFailure(.usage, tierFlags.joined(separator: ", ") + ": oMLX Claude Code sessions only")
    }
    if kind == .omlx && tool == .claude {
        let t = try choice(a, "--tier", OMLXTier.allCases.map(\.rawValue), fallback: "opus")
        req.tier = OMLXTier(rawValue: t) ?? .opus
        for t in OMLXTier.allCases { req.overrides[t] = a.values["--" + t.rawValue] }
    }
    if tool == .codex, let refused = codexOffered(kind) { throw refused }
    guard let exe = findTool(tool.rawValue) else {
        throw SessionFailure(.toolUnavailable, "\(tool.rawValue) is not installed (not on PATH)")
    }
    let p = try writeSessionProfile(req, source: discoverForSession(kind))
    var argv: [String]
    switch (tool, mode) {
    case (.claude, .interactive): argv = [exe, "--settings", p.path]
    case (.claude, .oneshot): argv = [exe, "--settings", p.path, "-p"]
    case (.codex, .interactive): argv = [exe, "-p", p.codexName ?? ""]
    case (.codex, .oneshot): argv = [exe, "exec", "-p", p.codexName ?? ""]
    }
    return PreparedCommand(profile: p, tool: tool, mode: mode, argv: argv + passthrough)
}

/// The `shell` line of `local command <kind> --tool <tool>` with no other flag: the menu's
/// copy items (4.6) take it from here, so the menu and the command print the same line.
func localCommandShell(kind: BackendKind, tool: SessionTool) throws(SessionFailure) -> String {
    try prepareCommand(kind: kind, tool: tool, mode: .interactive, a: LocalArgs(), passthrough: []).shell
}

/// Where the session's key comes from (4.5.3 `secret`). Never the key itself (decision Q3).
/// The helper is the one the profile was written with (`SessionProfile.credential`), resolved
/// at run time; a token in env that is a key (`holdsSecret`) was resolved at write time; a
/// placeholder token, or no credential, is no key at all.
private func secretJSON(_ c: PreparedCommand) -> [String: Any] {
    if let helper = c.profile.credential.helper {
        let by = c.tool == .codex ? "model_providers.\(c.profile.codexName ?? "").auth" : "apiKeyHelper"
        return ["in_output": false, "resolved_at": "run time", "by": by, "helper": helper]
    }
    if holdsSecret(c) {
        return ["in_output": false, "resolved_at": "write time", "by": "env " + ENV_TOKEN, "helper": NSNull()]
    }
    return ["in_output": false, "resolved_at": NSNull(), "by": NSNull(), "helper": NSNull()]
}

/// True when the written Claude Code profile holds a key: a non-empty `ANTHROPIC_AUTH_TOKEN`
/// other than the kind's placeholder. Since card k46 no kind writes one: strata, custom and
/// lmstudio keys are read by `backend-key` (`sessionCredential`); this reads the written file.
private func holdsSecret(_ c: PreparedCommand) -> Bool {
    guard c.tool == .claude else { return false }
    let doc = jsonRead(c.profile.path) as? [String: Any]
    let env = doc?["env"] as? [String: Any]
    guard let token = env?[ENV_TOKEN] as? String, !token.isEmpty else { return false }
    return token != placeholderToken(for: c.profile.request.kind)
}

private func commandJSON(_ c: PreparedCommand) -> [String: Any] {
    let p = c.profile
    var tiers: Any = NSNull()
    if let t = p.tiers {
        tiers = ["source": "omlx:claude_code", "opus": t.opus, "sonnet": t.sonnet, "haiku": t.haiku]
    }
    var policy: Any = NSNull()
    var warnings: [[String: Any]] = []
    if let pol = p.policy {
        policy = ["compact_window": jv(pol.compactWindow), "model_window": jv(pol.modelWindow),
                  "reason": pol.windowReason] as [String: Any]
        warnings = pol.warnings.map { w in
            let level = w.level == .danger ? "danger" : (w.level == .caution ? "caution" : "info")
            return ["level": level, "text": w.text]
        }
    }
    let prompt: Any = c.mode == .oneshot ? ["position": "append", "stdin": true] as [String: Any] : NSNull()
    return [
        "schema_version": LOCAL_SCHEMA_VERSION,
        "command": "local command",
        "ok": true,
        "kind": p.request.kind.rawValue,
        "tool": c.tool.rawValue,
        "mode": c.mode.rawValue,
        "model": jv(p.model),
        "tiers": tiers,
        "argv": c.argv,
        "prompt": prompt,
        "env": [String: String](),
        "shell": c.shell,
        "files": [["path": p.path, "mode": "0600", "holds_secret": holdsSecret(c)] as [String: Any]],
        "secret": secretJSON(c),
        "policy": policy,
        "warnings": warnings
    ]
}

private func localCommand(_ args: [String]) -> Int32 {
    let cmd = "local command"
    let json = args.firstIndex(of: "--format").map { $0 + 1 < args.count && args[$0 + 1] == "json" } ?? false
    do throws(SessionFailure) {
        let a = try parseLocalArgs(args, valued: SESSION_VALUED.union(["--mode", "--format"]), flags: [])
        let format = try choice(a, "--format", ["shell", "json"], fallback: "shell")
        let kind = try localKind(a)
        let tool = SessionTool(rawValue: try choice(a, "--tool", SessionTool.allCases.map(\.rawValue),
                                                    fallback: "claude")) ?? .claude
        let mode = SessionMode(rawValue: try choice(a, "--mode", ["interactive", "oneshot"],
                                                    fallback: "interactive")) ?? .interactive
        let c = try prepareCommand(kind: kind, tool: tool, mode: mode, a: a, passthrough: a.passthrough)
        if format == "json" {
            emitJSON(commandJSON(c))
        } else {
            print(c.shell)
        }
        return 0
    } catch let e {
        return fail(e, command: cmd, json: json)
    }
}

private func localRun(_ args: [String]) -> Int32 {
    let cmd = "local run"
    let argv: [String]
    do throws(SessionFailure) {
        let a = try parseLocalArgs(args, valued: SESSION_VALUED.union(["-p", "--cwd"]), flags: ["--stdin"])
        let kind = try localKind(a)
        let tool = SessionTool(rawValue: try choice(a, "--tool", SessionTool.allCases.map(\.rawValue),
                                                    fallback: "claude")) ?? .claude
        let prompt = a.values["-p"]
        if prompt != nil && a.flags.contains("--stdin") {
            throw SessionFailure(.usage, "-p and --stdin exclude each other")
        }
        let mode: SessionMode = (prompt != nil || a.flags.contains("--stdin")) ? .oneshot : .interactive
        if let dir = a.values["--cwd"], !FileManager.default.changeCurrentDirectoryPath(dir) {
            throw SessionFailure(.usage, "--cwd: cannot enter \(dir)")
        }
        let c = try prepareCommand(kind: kind, tool: tool, mode: mode, a: a, passthrough: a.passthrough)
        argv = c.argv + (prompt.map { [$0] } ?? [])
    } catch let e {
        return fail(e, command: cmd, json: false)
    }
    return fail(execTool(argv), command: cmd, json: false)
}

/// Replaces this process with `argv`: stdin, stdout, stderr, signals and the exit code are the
/// tool's own. Returns only when the tool cannot start.
private func execTool(_ argv: [String]) -> SessionFailure {
    let cargs = argv.map { strdup($0) } + [nil]
    execv(argv[0], cargs)
    return SessionFailure(.toolUnavailable, "cannot start \(argv[0]): \(String(cString: strerror(errno)))")
}

// MARK: - run (docs/05 5.4)

private let RUN_KINDS: [BackendKind] = BackendKind.allCases.filter { $0 != .unknown }

/// `run [<kind>] [-- claude arguments]`: starts `claude` on <kind>, or on the selected backend.
/// The profile is written again each time, because the port or the model can have changed. A
/// backend that does not serve is an error; official is never started in its place.
func runMain(_ args: [String]) -> Int32 {
    let argv: [String]
    do throws(SessionFailure) {
        argv = try runArgv(args)
    } catch let e {
        return fail(e, command: "run", json: false)
    }
    return fail(execTool(argv), command: "run", json: false)
}

private func runArgv(_ args: [String]) throws(SessionFailure) -> [String] {
    let a = try parseLocalArgs(args, valued: [], flags: [])
    guard a.positional.count <= 1 else {
        throw SessionFailure(.usage, "unexpected argument: \(a.positional.dropFirst().joined(separator: " ")) "
                             + "(claude arguments go after --)")
    }
    let kind = a.positional.first.map(BackendKind.init(rawValue:)) ?? Store.load().selectedKind
    guard let kind, RUN_KINDS.contains(kind) else {
        throw SessionFailure(.usage, "unknown kind: \(a.positional.first ?? "")", candidates: RUN_KINDS.map(\.rawValue))
    }
    guard let exe = findTool("claude") else {
        throw SessionFailure(.toolUnavailable, "claude is not installed (not on PATH)")
    }
    if kind == .official { return [exe] + a.passthrough }
    // Claude Code uses only the last --settings, so a second one would drop the profile.
    if a.passthrough.contains(where: { $0 == "--settings" || $0.hasPrefix("--settings=") }) {
        throw SessionFailure(.usage, "--settings cannot be combined with the \(kind.rawValue) profile: "
                             + "Claude Code uses only the last one")
    }
    let profile = try writeSessionProfile(SessionRequest(kind: kind), source: discoverForSession(kind))
    return [exe] + profile.claudeOptions + a.passthrough
}

// MARK: - local check (4.5.5)

private func localCheck(_ args: [String]) -> Int32 {
    let cmd = "local check"
    let json = args.contains("--json")
    var fields: [String: Any] = [:]
    do throws(SessionFailure) {
        let a = try parseLocalArgs(args, valued: ["--tool", "--model", "--timeout"], flags: ["--json"])
        guard a.passthrough.isEmpty else { throw SessionFailure(.usage, "local check takes no -- arguments") }
        let kind = try localKind(a)
        let tool = try choice(a, "--tool", ["api", "claude", "codex"], fallback: "api")
        let timeoutArg = a.values["--timeout"] ?? "120"
        guard let timeout = TimeInterval(timeoutArg), timeout > 0 else {
            throw SessionFailure(.usage, "bad --timeout: \(timeoutArg) (seconds, > 0)")
        }
        fields = ["kind": kind.rawValue, "tool": tool, "model": jv(a.values["--model"]),
                  "http_status": NSNull(), "elapsed_ms": NSNull(), "output_excerpt": NSNull()]
        let r: SessionFailure?
        if tool == "api" {
            r = try checkAPI(kind: kind, model: a.values["--model"], timeout: timeout, fields: &fields)
        } else {
            r = try checkTool(kind: kind, tool: SessionTool(rawValue: tool) ?? .claude, a: a, timeout: timeout,
                              fields: &fields)
        }
        if let e = r { return fail(e, command: cmd, json: json, extra: fields) }
    } catch let e {
        return fail(e, command: cmd, json: json, extra: fields)
    }
    var doc = fields
    doc["schema_version"] = LOCAL_SCHEMA_VERSION
    doc["command"] = cmd
    doc["ok"] = true
    doc["error"] = NSNull()
    if json {
        emitJSON(doc)
    } else {
        print("\(fields["kind"] ?? ""): OK (\(fields["tool"] ?? "")) model=\(fields["model"] ?? "")")
    }
    return 0
}

/// `--tool api`: one `roundTrip`, the function `check <kind>` calls. Returns the failure of a
/// round trip that did not pass; throws for the checks before it.
private func checkAPI(kind: BackendKind, model: String?, timeout: TimeInterval,
                      fields: inout [String: Any]) throws(SessionFailure) -> SessionFailure? {
    let src = discoverForSession(kind)
    let b = src.backend
    guard b.present else { throw SessionFailure(.absent, "\(kind.rawValue): not installed or not declared") }
    if kind == .omlx, src.requestKey?.isEmpty ?? true {
        throw SessionFailure(.keyUnavailable, "omlx: no auth.api_key in \(Paths.omlxSettings)")
    }
    guard b.serving else {
        let why = b.notes.last.map { " (\($0))" } ?? ""
        throw SessionFailure(.notServing, "\(kind.rawValue): not serving at \(b.base ?? "-")\(why)")
    }
    let ids = b.models.map(\.id)
    let sel: String
    if kind == .omlx {
        do {
            sel = try resolveOMLXSessionModels(tier: .opus, model: model, overrides: [:], backend: b,
                                               settings: src.omlxSettings).main
        } catch {
            throw SessionFailure(.usage, "omlx: no usable model: \(model ?? "(opus tier)")", candidates: ids)
        }
    } else {
        guard let m = model ?? b.model ?? ids.first else {
            throw SessionFailure(.usage, "\(kind.rawValue): no model listed")
        }
        guard model == nil || b.models.contains(where: { $0.id == m || $0.aliases.contains(m) }) else {
            throw SessionFailure(.usage, "\(kind.rawValue): not listed: \(m)", candidates: ids)
        }
        sel = m
    }
    fields["model"] = sel
    let r = roundTrip(src, model: sel, timeout: timeout)
    fields["http_status"] = r.status == 0 ? NSNull() : r.status
    fields["elapsed_ms"] = r.elapsedMs
    guard r.ok else {
        return SessionFailure(.roundTripFailed, "\(kind.rawValue): " + (r.error ?? "HTTP \(r.status)"))
    }
    return nil
}

/// `--tool claude|codex`: the oneshot command of `local command`, run with the fixed prompt.
private func checkTool(kind: BackendKind, tool: SessionTool, a: LocalArgs, timeout: TimeInterval,
                       fields: inout [String: Any]) throws(SessionFailure) -> SessionFailure? {
    let work = NSTemporaryDirectory() + "ccswitch-check-" + UUID().uuidString
    guard ensureDir(work) else { throw SessionFailure(.cannotWrite, "cannot create \(work)") }
    defer { try? FileManager.default.removeItem(atPath: work) }
    let lastMessage = work + "/last-message.txt"
    let extra = tool == .claude
        ? ["--output-format", "json"]
        : ["--skip-git-repo-check", "--ephemeral", "-C", work, "-o", lastMessage]
    let c = try prepareCommand(kind: kind, tool: tool, mode: .oneshot, a: a, passthrough: extra)
    fields["model"] = jv(c.profile.model)
    let started = Date()
    let r = runProcess(c.argv[0], Array(c.argv.dropFirst()) + [CHECK_PROMPT], timeout: timeout)
    fields["elapsed_ms"] = Int(Date().timeIntervalSince(started) * 1000)
    var text: String? = nil
    if tool == .claude {
        let obj = (try? JSONSerialization.jsonObject(with: Data(r.out.utf8))) as? [String: Any]
        text = obj?["result"] as? String
    } else {
        text = try? String(contentsOfFile: lastMessage, encoding: .utf8)
    }
    let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    fields["output_excerpt"] = trimmed.isEmpty ? NSNull() : String(trimmed.prefix(200))
    guard r.code == 0, !trimmed.isEmpty else {
        let why = r.err == "timeout" ? "timeout after \(Int(timeout)) s" : "exit \(r.code)"
        let tail = r.err.split(separator: "\n").last.map { ": " + $0 } ?? ""
        return SessionFailure(.roundTripFailed, "\(tool.rawValue) \(why), empty or failed result\(tail)")
    }
    return nil
}
