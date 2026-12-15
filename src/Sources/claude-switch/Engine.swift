import Foundation

struct SwitchResult {
    var ok: Bool
    var message: String
    var backup: String? = nil
}

// MARK: - status

func gatherStatus() -> StatusInfo {
    let cfg = Store.load()
    let ed = SettingsEditor()

    var st = StatusInfo()
    let lm = discoverLMStudio(cfg: cfg)
    let str = discoverStrata()
    let omx = discoverOMLX()

    var official = Backend(kind: .official, title: T("menu.official"), present: true)
    let kc = runProcess("/usr/bin/security",
                        ["find-generic-password", "-s", "Claude Safe Storage"], timeout: 5)
    official.serving = (kc.code == 0)
    if !official.serving {
        official.notes.append("keychain credential not found (login may be required)")
    }

    let cus = discoverCustom(cfg: cfg)
    let con = discoverConsole(cfg: cfg)
    let hyb = discoverHybrid(cfg: cfg, consoleBackend: con)
    st.backends = [official, con, hyb, lm, str, omx, cus]

    let g = globalSelection(cfg: cfg, editor: ed, discovered: [omx, str, lm])
    st.currentKind = g.kind
    st.currentModel = g.model
    st.currentBase = g.base
    return st
}

/// The backend, model and base URL that ~/.claude/settings.json selects for every session.
/// `gatherStatus` and `local status` both call it; `discovered` are the backends the caller
/// already discovered (`backendKind`). Reads local files only: no request is sent.
func globalSelection(cfg: StoreConfig, editor ed: SettingsEditor,
                     discovered: [Backend]) -> (kind: BackendKind, model: String?, base: String?) {
    let env = ed.currentEnv()
    let kind = backendKind(env: env, managedApiKeyHelper: ed.currentHasManagedApiKeyHelper(),
                           managedMcpServer: ed.currentHasManagedMcpServer(),
                           discovered: discovered)
    let model = kind == .hybrid ? (cfg.modelFor?["hybrid"] ?? cfg.modelFor?["console"]) : env[ENV_MODEL]
    return (kind, model, env[ENV_BASE])
}

/// The kind named by Claude Code settings: `env` is an env block (the `env` of settings.json
/// for `status`, the session's process environment for the status line). The one place that
/// maps an endpoint to a kind, so `status` and the status line name a session the same way.
/// `discovered` holds backends a caller already discovered; their `base` is matched first.
/// Without them only local files are read (no request), so the status line stays cheap:
/// oMLX's settings.json, Strata's instance files, LM Studio's server config port and 1234.
/// A caller that cannot read settings.json's apiKeyHelper or ~/.claude.json passes false.
/// An empty value counts as absent: a session profile writes "" for the keys it does not set.
func backendKind(env: [String: String], managedApiKeyHelper: Bool, managedMcpServer: Bool,
                 discovered: [Backend] = []) -> BackendKind {
    guard let base = env[ENV_BASE], !base.isEmpty else {
        if managedApiKeyHelper || env[ENV_APIKEY]?.isEmpty == false { return .console }
        return managedMcpServer ? .hybrid : .official
    }
    // oMLX before console: both write a managed apiKeyHelper (docs/04 4.3.7).
    let omlxBase = discovered.first { $0.kind == .omlx }?.base ?? readOMLXSettings()?.base
    if base == omlxBase { return .omlx }
    let consoleBase = Paths.consoleBaseOverride.map { $0.hasSuffix("/") ? String($0.dropLast()) : $0 }
    if managedApiKeyHelper, base == consoleBase { return .console }
    if let hit = discovered.first(where: { ($0.kind == .strata || $0.kind == .lmstudio) && $0.base == base }) {
        return hit.kind
    }
    if strataInstances().contains(where: { $0.base == base }) { return .strata }
    let lmPorts = [lmConfigPort(), 1234].compactMap { $0 }
    if lmPorts.contains(where: { "http://127.0.0.1:\($0)" == base }) { return .lmstudio }
    return .custom
}

// MARK: - env construction

/// The model of each Claude Code tier (the `opus`, `sonnet` and `haiku` aliases).
struct TierModels {
    var opus: String
    var sonnet: String
    var haiku: String
}

/// One-model form: every tier variable takes `model`. Tier form (`tiers` given, oMLX):
/// each tier variable takes its own model and the small/fast model is the haiku tier's.
func envSet(base: String, token: String?, model: String?, tiers: TierModels? = nil) -> [String: String] {
    var s = [ENV_BASE: base, ENV_ATTR: "0"]
    if let t = token, !t.isEmpty { s[ENV_TOKEN] = t }
    if let m = model, !m.isEmpty { s[ENV_MODEL] = m }
    if let t = tiers {
        s[ENV_OPUS] = t.opus
        s[ENV_SONNET] = t.sonnet
        s[ENV_HAIKU] = t.haiku
        s[ENV_SMALL] = t.haiku
        return s
    }
    if let m = model, !m.isEmpty {
        s[ENV_SMALL] = m
        s[ENV_SONNET] = m
        s[ENV_OPUS] = m
        s[ENV_HAIKU] = m
    }
    return s
}

/// env block of a session profile (`claude --settings <file>`): `set` plus every
/// MANAGED_KEYS key it leaves out, written as "". Claude Code merges the profile's env
/// over ~/.claude/settings.json key by key, so a key the profile omits keeps the global
/// value (a global ANTHROPIC_AUTH_TOKEN wins over the profile's apiKeyHelper; a global
/// tier model is requested from this backend).
/// Card k26 ran Claude Code 2.1.346 with each key absent, "" and a distinct value, alone and
/// over a global value; "" behaved as absent and hid the global value for every key it ran:
/// ANTHROPIC_AUTH_TOKEN, ANTHROPIC_API_KEY (key sent), ANTHROPIC_BASE_URL (host),
/// ANTHROPIC_MODEL, ANTHROPIC_DEFAULT_{OPUS,SONNET,HAIKU}_MODEL, ANTHROPIC_SMALL_FAST_MODEL
/// (model requested), CLAUDE_CODE_MAX_CONTEXT_TOKENS, CLAUDE_CODE_AUTO_COMPACT_WINDOW
/// (/context window) and CLAUDE_CODE_ATTRIBUTION_HEADER (billing header in the system prompt).
func sessionProfileEnv(_ set: [String: String]) -> [String: String] {
    var env = set
    for k in MANAGED_KEYS where env[k] == nil { env[k] = "" }
    return env
}

/// How a Claude Code session on a backend is given its key: the managed apiKeyHelper, read at
/// each call, or a token written in env. Never both, and never a key in env (docs/04 decision Q3).
struct SessionCredential {
    /// argv of the managed key helper, or nil for none. Codex runs it as `auth.command` and
    /// `auth.args`; `local command` prints it as `secret.helper`.
    let helper: [String]?
    /// `ANTHROPIC_AUTH_TOKEN` value, or nil for none.
    let token: String?

    /// The helper as Claude Code's `apiKeyHelper`, a shell line (`apiKeyHelperLine`).
    var apiKeyHelper: String? { helper.map(apiKeyHelperLine) }
}

/// The one place that decides a session's credential, for the session profile, the global
/// switch and the Codex profile. `endpoint` is the base URL the session sends requests to, as
/// written next to the helper (`ANTHROPIC_BASE_URL`, Codex's `base_url`); `discoveredToken` is
/// the key the backend's discovery used (`Backend.token`).
/// - console: the managed helper `keychain-key` (`endpoint` is not passed to it).
/// - omlx: the managed helper `backend-key omlx --for <endpoint>`.
/// - strata, custom with a key: the managed helper `backend-key <kind> --for <endpoint>`; the key
///   stays in the backend's own file (Strata's instance file, claude-switch's config.json), and
///   `backend-key` prints it only while that kind is still configured with `endpoint` (card k30).
/// - strata, custom without a key: the placeholder token, so no credential of another source
///   is sent to that server (card k26 c8).
/// - lmstudio: its discovered token, the placeholder unless the user stored one.
/// - official, hybrid: neither (subscription login).
/// A session profile writes a nil helper as "": a profile without the key inherits the global
/// apiKeyHelper (after `switch console` that sends the Console key to the session's server, and
/// a hybrid session pays with it instead of the subscription). Card k26 ran Claude Code 2.1.346:
/// "" sent no x-api-key, the same as no helper anywhere.
func sessionCredential(_ kind: BackendKind, endpoint: String, discoveredToken: String?) -> SessionCredential {
    let hasKey = discoveredToken?.isEmpty == false
    let backendKeyHelper = [selfExe(), BACKEND_KEY_HELPER_ARG, kind.rawValue, BACKEND_KEY_FOR_ARG, endpoint]
    switch kind {
    case .console:
        return SessionCredential(helper: consoleKeyHelper(), token: nil)
    case .omlx:
        return SessionCredential(helper: backendKeyHelper, token: nil)
    case .strata, .custom:
        guard hasKey else { return SessionCredential(helper: nil, token: placeholderToken(for: kind)) }
        return SessionCredential(helper: backendKeyHelper, token: nil)
    case .lmstudio:
        return SessionCredential(helper: nil, token: hasKey ? discoveredToken : placeholderToken(for: kind))
    default:
        return SessionCredential(helper: nil, token: nil)
    }
}

func backendFor(_ kind: BackendKind) -> Backend? {
    let cfg = Store.load()
    switch kind {
    case .console:  return discoverConsole(cfg: cfg)
    case .hybrid:   return discoverHybrid(cfg: cfg)
    case .lmstudio: return discoverLMStudio(cfg: cfg)
    case .strata:   return discoverStrata()
    case .custom:   return discoverCustom(cfg: cfg)
    case .omlx:     return discoverOMLX()
    default:        return nil
    }
}

/// One discovery of a backend and, for oMLX, one read of its settings.json. A command passes
/// this value to every function it calls, so one run sends each discovery request once.
struct SessionBackend {
    let backend: Backend
    let omlxSettings: OMLXSettings?

    /// The key a request to this backend sends: oMLX's `auth.api_key`, else the discovered token.
    var requestKey: String? {
        backend.kind == .omlx ? omlxSettings?.key : backend.token
    }
}

func discoverForSession(_ kind: BackendKind) -> SessionBackend {
    guard kind == .omlx else {
        return SessionBackend(backend: backendFor(kind) ?? Backend(kind: kind, title: "?"), omlxSettings: nil)
    }
    let s = readOMLXSettings()
    return SessionBackend(backend: discoverOMLX(s), omlxSettings: s)
}

// MARK: - context policy

/// Executable to call back into for the profile status line and apiKeyHelper.
func selfExe() -> String {
    if let p = Bundle.main.executablePath, FileManager.default.isExecutableFile(atPath: p) { return p }
    let arg0 = CommandLine.arguments.first ?? "claude-switch"
    if arg0.hasPrefix("/") { return arg0 }
    let full = (FileManager.default.currentDirectoryPath as NSString).appendingPathComponent(arg0)
    if FileManager.default.isExecutableFile(atPath: full) {
        return URL(fileURLWithPath: full).standardized.path
    }
    return arg0
}

/// argv of the Console key helper `keychain-key` (macOS Keychain). `sessionCredential` gives it
/// to console sessions; `switch console` and `ask`'s profile write it too.
func consoleKeyHelper() -> [String] {
    [selfExe(), MANAGED_KEY_HELPER_ARG]
}

/// A helper argv as an `apiKeyHelper` value, which Claude Code runs with a shell: the executable
/// in double quotes (the form `isManagedApiKeyHelper` matches), each argument through `shellQuote`.
func apiKeyHelperLine(_ argv: [String]) -> String {
    (["\"\(argv[0])\""] + argv.dropFirst().map(shellQuote)).joined(separator: " ")
}

/// `scheme://host:port/path` of a URL: scheme and host lowercased, the scheme's default port
/// written out, trailing "/" removed; query and user info are not part of it. Nil for a URL
/// without scheme, host, or a port claude-switch can tell.
func endpointIdentity(_ url: String) -> String? {
    guard let c = URLComponents(string: url), let scheme = c.scheme?.lowercased(),
          let host = c.host?.lowercased(), !host.isEmpty else { return nil }
    let defaultPort = ["http": 80, "https": 443][scheme]
    guard let port = c.port ?? defaultPort else { return nil }
    var path = c.path
    while path.hasSuffix("/") { path.removeLast() }
    return "\(scheme)://\(host):\(port)\(path)"
}

/// True when `given`, the URL a helper was written for, names the endpoint `base`: the same
/// `endpointIdentity`, or that of `base` followed by `/v1` (Codex's `base_url`, docs/04 4.4.2).
func endpointMatches(_ given: String, base: String) -> Bool {
    guard let g = endpointIdentity(given), let b = endpointIdentity(base) else { return false }
    return g == b || g == b + "/v1"
}

/// Why `backend-key` printed no key: one line for stderr.
struct BackendKeyRefusal: Error {
    let message: String
}

/// The commands that write a `backend-key` helper again, for the refusal line.
private func rewriteCommands(_ kind: BackendKind) -> String {
    var cmds = ["claude-switch profile \(kind.rawValue)"]
    if codexOffered(kind) == nil { cmds.append("claude-switch profile \(kind.rawValue) --tool codex") }
    cmds.append("claude-switch switch \(kind.rawValue)")
    return cmds.joined(separator: " | ")
}

/// Key printed by `backend-key <kind> --for <endpoint>`. Each source is a local file, read at
/// each call (docs/04 4.3.3), and the key is given only while that source still names
/// `endpoint` (`endpointMatches`), so a key the user changed together with the address is not
/// sent to the address a profile was written for (card k30):
/// - omlx: `auth.api_key` of `~/.omlx/settings.json`, when its connect address is `endpoint`.
/// - strata: `api_key` of the instance file whose `http://host:port` is `endpoint`.
/// - custom: the token declared with `custom set`, when its base URL is `endpoint`.
/// `endpoint` nil is the form written before card k30 (`backend-key <kind>`): refused for
/// every kind, so a profile or settings.json written by an older claude-switch sends no key
/// until it is written again.
func backendKey(_ kind: BackendKind, for endpoint: String?) throws(BackendKeyRefusal) -> String {
    let name = "\(BACKEND_KEY_HELPER_ARG) \(kind.rawValue)"
    guard let endpoint else {
        throw BackendKeyRefusal(message: "\(name): no \(BACKEND_KEY_FOR_ARG) <base URL>: this helper was written by an "
                                + "older claude-switch. Write it again: \(rewriteCommands(kind))")
    }
    let mismatch = { (now: String) in
        BackendKeyRefusal(message: "\(name): \(endpoint) is not \(kind.rawValue)'s address now (\(now)). "
                          + "Write it again: \(rewriteCommands(kind))")
    }
    let key: String?
    switch kind {
    case .omlx:
        guard let s = readOMLXSettings() else {
            throw BackendKeyRefusal(message: "\(name): cannot read \(Paths.omlxSettings)")
        }
        guard endpointMatches(endpoint, base: s.base) else { throw mismatch(s.base) }
        key = s.key
    case .strata:
        let insts = strataInstances()
        guard let inst = insts.first(where: { endpointMatches(endpoint, base: $0.base) }) else {
            throw mismatch(insts.isEmpty ? "no instance file" : insts.map(\.base).joined(separator: ", "))
        }
        key = inst.apiKey
    case .custom:
        guard let c = Store.load().custom, !c.base.isEmpty else { throw mismatch("not declared") }
        guard endpointMatches(endpoint, base: c.base) else { throw mismatch(c.base) }
        key = c.token
    default:
        throw BackendKeyRefusal(message: "\(name): no key source")
    }
    guard let k = key, !k.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        throw BackendKeyRefusal(message: "\(name): no key for \(endpoint)")
    }
    return k
}

func mcpExtraEnv() -> [String: String] {
    var e: [String: String] = [:]
    if let cb = Paths.consoleBaseOverride, !cb.isEmpty { e["CLAUDE_SWITCH_CONSOLE_BASE"] = cb }
    if let kf = Paths.keychainFileOverride, !kf.isEmpty { e["CLAUDE_SWITCH_KEYCHAIN_FILE"] = kf }
    return e
}

/// Real context window of a model as the backend reports it (/v1/models meta.n_ctx).
/// oMLX: the smallest window over the main model and the three tier models (`tierModels`),
/// because CLAUDE_CODE_MAX_CONTEXT_TOKENS applies to every tier of the session.
func modelWindow(_ b: Backend, _ model: String?, tierModels: [String] = []) -> Int? {
    if b.kind == .omlx {
        let ids = [model].compactMap { $0 } + tierModels
        return ids.compactMap { id in b.models.first { $0.id == id }?.ctx }.min()
    }
    if let m = model, let hit = b.models.first(where: { $0.id == m || $0.aliases.contains(m) }), let c = hit.ctx {
        return c
    }
    return b.models.compactMap { $0.ctx }.max()
}

/// The user's own compaction settings, as Claude Code would apply them.
/// The profile never raises these; it only pins a smaller window, and says so.
func userCompact(model: String?) -> (window: Int?, enabled: Bool) {
    let doc = (try? SettingsEditor().readDoc()) ?? [:]
    let enabled = (doc["autoCompactEnabled"] as? Bool) ?? true
    var w: Int? = nil
    if let v = doc["autoCompactWindow"] as? Int { w = v }
    else if let v = doc["autoCompactWindow"] as? String { w = parseTokenAmount(v) }
    if let m = model, let ms = doc["modelSettings"] as? [String: Any],
       let entry = ms[m] as? [String: Any] {
        if let v = entry["autoCompactWindow"] as? Int { w = v }
        else if let v = entry["autoCompactWindow"] as? String { w = parseTokenAmount(v) }
    }
    return (w, enabled)
}

/// The user's own status line, so our warning can be appended instead of replacing it.
func userStatusLineCommand() -> String? {
    let doc = (try? SettingsEditor().readDoc()) ?? [:]
    guard let sl = doc["statusLine"] as? [String: Any],
          (sl["type"] as? String) == "command",
          let cmd = sl["command"] as? String, !cmd.isEmpty else { return nil }
    if cmd.contains(selfExe()) { return nil }   // our own, avoids recursion
    return cmd
}

/// The policy that a session on this backend should run under. `omlx` carries the
/// session's tier models; without it the tiers of oMLX's settings.json are used.
/// `source`: the caller's discovery; without it the backend is discovered here.
func policyFor(_ kind: BackendKind, model: String? = nil, omlx: OMLXSessionModels? = nil,
               source: SessionBackend? = nil) -> ContextPolicy {
    let cfg = Store.load()
    let ov = cfg.policyFor?[kind.rawValue] ?? BackendPolicy()
    guard kind != .official && kind != .console && kind != .hybrid else {
        return derivePolicy(kind: kind, model: model, modelWindow: nil, residency: nil, ov: ov)
    }
    let src = source ?? discoverForSession(kind)
    let b = src.backend
    if kind == .omlx {
        return omlxPolicy(b, settings: src.omlxSettings, model: model, omlx: omlx, ov: ov)
    }
    let sel = model ?? cfg.modelFor?[kind.rawValue] ?? b.model
    let res = (kind == .strata) ? Watch.residency() : nil
    let uc = userCompact(model: sel)
    return derivePolicy(kind: kind, model: sel, modelWindow: modelWindow(b, sel),
                        residency: res, ov: ov, base: b.base, userWindow: uc.window,
                        autoCompactEnabled: uc.enabled)
}

/// oMLX's tiers are not stored in `Store` (decision Q1), so the model and the tiers come
/// from `omlx` or from oMLX's settings.json, never from `cfg.modelFor`.
private func omlxPolicy(_ b: Backend, settings s: OMLXSettings?, model: String?, omlx: OMLXSessionModels?,
                        ov: BackendPolicy) -> ContextPolicy {
    let models = omlx ?? (try? resolveOMLXSessionModels(tier: .opus, model: model, overrides: [:],
                                                        backend: b, settings: s))
    let sel = models?.main ?? model ?? b.model
    let tierIds = models.map { [$0.tiers.opus, $0.tiers.sonnet, $0.tiers.haiku] } ?? (s?.tierModels ?? [])
    let window = modelWindow(b, sel, tierModels: tierIds)
    let res = b.base.map { omlxResidency(base: $0, maxContext: window, key: s?.key) }
    let uc = userCompact(model: sel)
    var p = derivePolicy(kind: .omlx, model: sel, modelWindow: window, residency: res, ov: ov,
                         base: b.base, userWindow: uc.window, autoCompactEnabled: uc.enabled)
    // The three limits of oMLX's inputs (docs/04 4.3.5).
    p.warnings.append(PolicyWarning(level: .info, text: T("policy.omlx.capmoment")))
    p.warnings.append(PolicyWarning(level: .info, text: T("policy.omlx.avgprefill")))
    p.warnings.append(PolicyWarning(level: .info, text: T("policy.omlx.capassumed")))
    return p
}

// MARK: - switching

func switchTo(_ kind: BackendKind, model: String? = nil, autoStart: Bool = true) -> SwitchResult {
    let ed = SettingsEditor()
    let cfg = Store.load()
    logEvent("switch.start", ["to": kind.rawValue, "model": model ?? ""])

    switch kind {
    case .official:
        do {
            let b = try ed.apply(set: [:], remove: MANAGED_KEYS,
                                 clearManagedApiKeyHelper: true, tag: "to-official")
            try ed.setManagedMcpServer(enabled: false, command: selfExe())
            logEvent("switch.ok", ["to": "official", "backup": b ?? ""])
            return SwitchResult(ok: true,
                message: T("switch.ok") + " → " + T("menu.official"), backup: b)
        } catch let e as SettingsFailure {
            logEvent("switch.fail", ["to": "official", "error": e.message])
            return SwitchResult(ok: false, message: e.message)
        } catch {
            logEvent("switch.fail", ["to": "official", "error": "\(error)"])
            return SwitchResult(ok: false, message: "\(error)")
        }

    case .console:
        let b = discoverConsole(cfg: cfg, forceRefresh: true)
        guard b.present else {
            let msg = T("note.console.nokey")
            logEvent("switch.fail", ["to": "console", "error": msg])
            return SwitchResult(ok: false, message: msg)
        }
        guard b.serving else {
            let msg = T("note.console.down")
            logEvent("switch.fail", ["to": "console", "error": msg])
            return SwitchResult(ok: false, message: msg)
        }
        let sel: String?
        if let m = model {
            if m == "auto" || m == "default" || m.isEmpty {
                Store.setModel(kind: "console", model: nil)
                sel = nil
            } else {
                Store.setModel(kind: "console", model: m)
                sel = m
            }
        } else {
            sel = cfg.modelFor?["console"]
        }
        var set: [String: String] = [:]
        if let m = sel, !m.isEmpty { set[ENV_MODEL] = m }
        if let cb = Paths.consoleBaseOverride, !cb.isEmpty {
            set[ENV_BASE] = cb.hasSuffix("/") ? String(cb.dropLast()) : cb
        }
        let rem = MANAGED_KEYS.filter { set[$0] == nil }
        do {
            let bk = try ed.apply(set: set, remove: rem,
                                  setApiKeyHelper: apiKeyHelperLine(consoleKeyHelper()),
                                  tag: "to-console")
            try ed.setManagedMcpServer(enabled: false, command: selfExe())
            logEvent("switch.ok", ["to": "console", "model": sel ?? "auto",
                                   "key": b.token ?? "", "backup": bk ?? ""])
            return SwitchResult(ok: true,
                message: T("switch.ok") + " → \(b.title) · \(sel ?? "auto")", backup: bk)
        } catch let e as SettingsFailure {
            logEvent("switch.fail", ["to": "console", "error": e.message])
            return SwitchResult(ok: false, message: e.message)
        } catch {
            logEvent("switch.fail", ["to": "console", "error": "\(error)"])
            return SwitchResult(ok: false, message: "\(error)")
        }

    case .hybrid:
        let b = discoverConsole(cfg: cfg, forceRefresh: true)
        guard b.present else {
            let msg = T("note.console.nokey")
            logEvent("switch.fail", ["to": "hybrid", "error": msg])
            return SwitchResult(ok: false, message: msg)
        }
        guard b.serving else {
            let msg = T("note.console.down")
            logEvent("switch.fail", ["to": "hybrid", "error": msg])
            return SwitchResult(ok: false, message: msg)
        }
        let sel: String?
        if let m = model {
            if m == "auto" || m == "default" || m.isEmpty {
                Store.setModel(kind: "hybrid", model: nil)
                sel = Store.load().modelFor?["console"]
            } else {
                Store.setModel(kind: "hybrid", model: m)
                sel = m
            }
        } else {
            sel = cfg.modelFor?["hybrid"] ?? cfg.modelFor?["console"]
        }
        do {
            let bk = try ed.apply(set: [:], remove: MANAGED_KEYS,
                                  clearManagedApiKeyHelper: true, tag: "to-hybrid")
            try ed.setManagedMcpServer(enabled: true, command: selfExe(), extraEnv: mcpExtraEnv())
            logEvent("switch.ok", ["to": "hybrid", "model": sel ?? "auto",
                                   "key": b.token ?? "", "backup": bk ?? ""])
            return SwitchResult(ok: true,
                message: T("switch.ok") + " → \(T("menu.hybrid")) · \(sel ?? "auto")", backup: bk)
        } catch let e as SettingsFailure {
            logEvent("switch.fail", ["to": "hybrid", "error": e.message])
            return SwitchResult(ok: false, message: e.message)
        } catch {
            logEvent("switch.fail", ["to": "hybrid", "error": "\(error)"])
            return SwitchResult(ok: false, message: "\(error)")
        }

    case .lmstudio, .strata, .custom:
        var b = backendFor(kind) ?? Backend(kind: kind, title: "?")
        // A declared endpoint has nothing we can start: the user starts that server.
        if !b.serving && autoStart, kind != .custom {
            if kind == .lmstudio {
                if startLMStudioServer() { b = discoverLMStudio(cfg: cfg) }
            } else {
                if launchStrataApp(), let bb = waitForStrataServing(timeout: 30) { b = bb }
            }
        }
        guard b.serving, let base = b.base else {
            var msg = T("note.custom.down")
            if kind == .lmstudio { msg = T("note.lm.startfail") }
            else if kind == .strata { msg = T("note.strata.down") }
            logEvent("switch.fail", ["to": kind.rawValue, "error": msg])
            return SwitchResult(ok: false, message: msg)
        }
        let sel = model ?? cfg.modelFor?[kind.rawValue] ?? b.model
        var note = ""
        if let mid = sel, let m = b.models.first(where: { $0.id == mid }), let ctx = m.ctx, ctx < 25000 {
            note = "  ⚠ ctx \(ctx) < 25k"
        }
        let pol = policyFor(kind, model: sel)
        let cred = sessionCredential(kind, endpoint: base, discoveredToken: b.token)
        do {
            var set = envSet(base: base, token: cred.token, model: sel)
            for (k, v) in policyEnv(pol) { set[k] = v }
            // A token another backend left in settings.json is removed when this kind writes
            // none: it would take precedence over the managed helper (docs/04 4.3.3).
            let rem = set[ENV_TOKEN] == nil ? [ENV_APIKEY, ENV_TOKEN] : [ENV_APIKEY]
            let bk = try ed.apply(set: set, remove: rem,
                                  setApiKeyHelper: cred.apiKeyHelper,
                                  clearManagedApiKeyHelper: cred.apiKeyHelper == nil,
                                  tag: "to-\(kind.rawValue)")
            try? ed.setManagedMcpServer(enabled: false, command: selfExe())
            if let m = sel { Store.setModel(kind: kind.rawValue, model: m) }
            logEvent("switch.ok", ["to": kind.rawValue, "base": base, "model": sel ?? "",
                                   "token": cred.token ?? "", "backup": bk ?? ""])
            var w = ""
            if let worst = pol.warnings.first(where: { $0.level == .danger }) ?? pol.warnings.first {
                w = "\n⚠ " + worst.text
            }
            return SwitchResult(ok: true,
                message: T("switch.ok") + " → \(b.title) · \(sel ?? "-")" + note + w, backup: bk)
        } catch let e as SettingsFailure {
            logEvent("switch.fail", ["to": kind.rawValue, "error": e.message])
            return SwitchResult(ok: false, message: e.message)
        } catch {
            logEvent("switch.fail", ["to": kind.rawValue, "error": "\(error)"])
            return SwitchResult(ok: false, message: "\(error)")
        }

    case .omlx:
        return switchToOMLX(model: model, editor: ed)

    default:
        return SwitchResult(ok: false, message: "unsupported target: \(kind.rawValue)")
    }
}

/// Global `switch omlx` (docs/04 4.3.6, global column): the MANAGED_KEYS env of the tier form
/// and the managed `backend-key omlx --for <base>` apiKeyHelper, nothing else. Every other MANAGED_KEYS key
/// is removed, so a token another backend left in settings.json does not take precedence over
/// the helper. The tiers are read from oMLX's settings.json and not stored (decision Q1).
/// oMLX is not started: a stopped server refuses the switch and leaves the file as it was.
private func switchToOMLX(model: String?, editor ed: SettingsEditor) -> SwitchResult {
    let src = discoverForSession(.omlx)
    let b = src.backend
    guard b.serving, let base = b.base else {
        let msg = b.notes.last ?? T("note.omlx.down")
        logEvent("switch.fail", ["to": "omlx", "error": msg])
        return SwitchResult(ok: false, message: msg)
    }
    let models: OMLXSessionModels
    do {
        // "auto" and "default" mean the opus tier, as for the other kinds' stored model.
        let explicit = (model == "auto" || model == "default" || model?.isEmpty == true) ? nil : model
        models = try resolveOMLXSessionModels(tier: .opus, model: explicit, overrides: [:], backend: b,
                                              settings: src.omlxSettings)
    } catch let e as OMLXModelFailure {
        logEvent("switch.fail", ["to": "omlx", "error": e.message])
        return SwitchResult(ok: false, message: e.message)
    } catch {
        logEvent("switch.fail", ["to": "omlx", "error": "\(error)"])
        return SwitchResult(ok: false, message: "\(error)")
    }
    let pol = policyFor(.omlx, omlx: models, source: src)
    var set = envSet(base: base, token: nil, model: models.main, tiers: models.tiers)
    for (k, v) in policyEnv(pol) { set[k] = v }
    let rem = MANAGED_KEYS.filter { set[$0] == nil }
    do {
        let bk = try ed.apply(set: set, remove: rem,
                              setApiKeyHelper: sessionCredential(.omlx, endpoint: base, discoveredToken: nil).apiKeyHelper,
                              tag: "to-omlx")
        try ed.setManagedMcpServer(enabled: false, command: selfExe())
        logEvent("switch.ok", ["to": "omlx", "base": base, "model": models.main,
                               "opus": models.tiers.opus, "sonnet": models.tiers.sonnet,
                               "haiku": models.tiers.haiku, "backup": bk ?? ""])
        var w = ""
        // Only a danger line is shown: the info lines describe omlxPolicy's inputs, and the
        // caution about autoCompactWindow concerns the session profile, which this switch does not write.
        if let worst = pol.warnings.first(where: { $0.level == .danger }) {
            w = "\n⚠ " + worst.text
        }
        return SwitchResult(ok: true,
            message: T("switch.ok") + " → \(b.title) · \(models.main)" + w
                + "\n" + T("switch.omlx.profile"), backup: bk)
    } catch let e as SettingsFailure {
        logEvent("switch.fail", ["to": "omlx", "error": e.message])
        return SwitchResult(ok: false, message: e.message)
    } catch {
        logEvent("switch.fail", ["to": "omlx", "error": "\(error)"])
        return SwitchResult(ok: false, message: "\(error)")
    }
}

// MARK: - session launcher profile file

/// Variables `omlx-cli launch claude` sets that only the oMLX session profile carries
/// (docs/04 4.3.6). They are not in MANAGED_KEYS, so the global switch leaves them alone.
private let OMLX_PROFILE_ENV: [String: String] = [
    "API_TIMEOUT_MS": "3000000",
    "CLAUDE_CODE_AUTO_MODE_SERVER": "0"
]

/// Writes <AppSupport>/profiles/claude/<kind>.json (`Paths.profileDir`), a full Claude Code settings file:
/// env block + the context policy (autoCompactWindow / window env) + the resident
/// token status line. Returns (path, command, policy, credential).
/// `omlx` carries the tier models resolved by the caller; without it the tiers of oMLX's
/// settings.json are used, and an unknown tier model stops the write.
/// `source`: the caller's discovery; without it the backend is discovered here.
func writeProfileFile(kind: BackendKind, model: String?, statusLine: Bool? = nil,
                      omlx: OMLXSessionModels? = nil,
                      source: SessionBackend? = nil)
    -> (path: String, command: String, policy: ContextPolicy, credential: SessionCredential)? {
    guard kind == .console || kind == .hybrid || kind == .lmstudio || kind == .strata || kind == .custom
            || kind == .omlx else { return nil }
    let cfg = Store.load()
    let src = source ?? discoverForSession(kind)
    let b = src.backend
    guard b.serving, let base = b.base else { return nil }
    let cred = sessionCredential(kind, endpoint: base, discoveredToken: b.token)
    let ov = cfg.policyFor?[kind.rawValue] ?? BackendPolicy()
    let wantLine = statusLine ?? (ov.statusLine ?? true)
    let cmd: String? = wantLine ? "\"\(selfExe())\" statusline || true" : nil

    let sel: String?
    var doc: [String: Any]
    var set: [String: String]
    let pol: ContextPolicy
    var extraFlags = ""
    var tiers: TierModels? = nil
    if kind == .console {
        sel = (model == "auto" || model == "default") ? nil : (model ?? cfg.modelFor?["console"])
        pol = policyFor(.console, model: sel)
        set = [:]
        if let m = sel, !m.isEmpty { set[ENV_MODEL] = m }
        if let cb = Paths.consoleBaseOverride, !cb.isEmpty {
            set[ENV_BASE] = cb.hasSuffix("/") ? String(cb.dropLast()) : cb
        }
        doc = [:]
        if let cmd = cmd { doc["statusLine"] = ["type": "command", "command": cmd] }
    } else if kind == .hybrid {
        sel = (model == "auto" || model == "default") ? nil : (model ?? cfg.modelFor?["hybrid"] ?? cfg.modelFor?["console"])
        pol = policyFor(.hybrid, model: sel)
        set = [:]
        doc = [:]
        if let cmd = cmd { doc["statusLine"] = ["type": "command", "command": cmd] }
        let mcpPath = Paths.profileDir(.claude) + "/hybrid.mcp.json"
        let mcpDoc: [String: Any] = [
            "mcpServers": [
                MCP_SERVER_NAME: [
                    "type": "stdio",
                    "command": selfExe(),
                    "args": [MANAGED_MCP_ARG],
                    "env": mcpExtraEnv()
                ] as [String: Any]
            ]
        ]
        guard jsonWrite(mcpPath, mcpDoc, fileMode: 0o600) else { return nil }
        extraFlags = " --mcp-config \"\(mcpPath)\""
    } else if kind == .omlx {
        guard let models = omlx ?? (try? resolveOMLXSessionModels(tier: .opus, model: model, overrides: [:],
                                                                  backend: b, settings: src.omlxSettings))
        else { return nil }
        sel = models.main
        tiers = models.tiers
        pol = policyFor(.omlx, omlx: models, source: src)
        // ANTHROPIC_AUTH_TOKEN stays "" (sessionProfileEnv): the key is read at each request
        // by `backend-key omlx --for <base>` (`cred`).
        set = envSet(base: base, token: nil, model: models.main, tiers: models.tiers)
        for (k, v) in policyEnv(pol) { set[k] = v }
        for (k, v) in OMLX_PROFILE_ENV { set[k] = v }
        doc = ["permissions": ["deny": ["LSP"]],
               "useAutoModeDuringPlan": false]
        let st = policySettings(pol, statusLineCommand: cmd)
        for (k, v) in st { doc[k] = v }
    } else {
        sel = model ?? cfg.modelFor?[kind.rawValue] ?? b.model
        set = envSet(base: base, token: cred.token, model: sel)
        pol = policyFor(kind, model: sel, source: src)
        for (k, v) in policyEnv(pol) { set[k] = v }
        doc = [:]
        let st = policySettings(pol, statusLineCommand: cmd)
        for (k, v) in st { doc[k] = v }
    }
    doc["env"] = sessionProfileEnv(set)
    doc["apiKeyHelper"] = cred.apiKeyHelper ?? ""
    var meta: [String: Any] = [
        "kind": kind.rawValue, "model": sel ?? "",
        "compact_window": pol.compactWindow ?? 0,
        "model_window": pol.modelWindow ?? 0,
        "resident_budget_tokens": pol.resident?.budgetTokens ?? 0,
        "resident_cap_mib": pol.resident?.capMib ?? 0,
        "sessions": pol.sessions,
        "reason": pol.windowReason,
        "written": ISO8601DateFormatter().string(from: Date())
    ]
    if let t = tiers {
        meta["tiers"] = ["source": "omlx:claude_code", "opus": t.opus, "sonnet": t.sonnet, "haiku": t.haiku]
    }
    doc["_ccswitch"] = meta

    let path = Paths.profileDir(.claude) + "/" + kind.rawValue + ".json"
    // Owner-only from the first byte: an lmstudio profile holds the token the user stored.
    guard jsonWrite(path, doc, fileMode: 0o600) else { return nil }
    logEvent("profile.write", ["kind": kind.rawValue, "model": sel ?? "",
                               "compact_window": pol.compactWindow ?? 0,
                               "model_window": pol.modelWindow ?? 0,
                               "resident_tokens": pol.resident?.budgetTokens ?? 0,
                               "statusline": wantLine])
    return (path, "claude --settings \"\(path)\"\(extraFlags)", pol, cred)
}

// MARK: - session profile (shared by `profile` and `local command` / `local run`, docs/04 4.5.1)

enum SessionTool: String, CaseIterable {
    case claude, codex
}

/// Why a session profile was not written. `code` names the case; `local` maps it to an exit
/// code (docs/04 4.5.6) and `profile` to its own message and exit 1.
struct SessionFailure: Error {
    enum Code: String {
        case usage
        case absent
        case notServing = "not_serving"
        case toolUnavailable = "tool_unavailable"
        case cannotWrite = "cannot_write"
        case roundTripFailed = "round_trip_failed"
        case keyUnavailable = "key_unavailable"
    }
    let code: Code
    let message: String
    var candidates: [String]? = nil

    init(_ code: Code, _ message: String, candidates: [String]? = nil) {
        self.code = code
        self.message = message
        self.candidates = candidates
    }
}

struct SessionRequest {
    var kind: BackendKind
    var tool: SessionTool = .claude
    /// oMLX only: the tier whose model is the session's main model.
    var tier: OMLXTier = .opus
    var model: String? = nil
    /// oMLX only: tier models for this profile, over oMLX's settings.json.
    var overrides: [OMLXTier: String] = [:]
    var statusLine: Bool? = nil
}

/// A written session profile and what a caller needs to start the session from it.
struct SessionProfile {
    let request: SessionRequest
    let path: String
    let model: String?
    let tiers: TierModels?
    /// Claude Code only (`policyFor`); nil for Codex.
    let policy: ContextPolicy?
    /// Codex only: the `-p` profile name.
    let codexName: String?
    /// The line `profile <kind>` prints (`claude --settings "<path>"`). Claude Code only.
    let claudeCommand: String?
    /// The credential the profile was written with (`sessionCredential`).
    let credential: SessionCredential
}

/// Writes the profile of `r` from one discovery `src`. Checks run before anything is written:
/// the tool is offered on the kind, the backend is present, oMLX's key can be read, the
/// backend serves, and every requested model is listed.
func writeSessionProfile(_ r: SessionRequest, source src: SessionBackend) throws(SessionFailure) -> SessionProfile {
    if r.tool == .codex {
        let p = try writeCodexProfile(kind: r.kind, model: r.model, source: src)
        return SessionProfile(request: r, path: p.path, model: p.model, tiers: nil, policy: nil,
                              codexName: p.name, claudeCommand: nil, credential: p.credential)
    }
    let b = src.backend
    guard b.present else {
        throw SessionFailure(.absent, "\(r.kind.rawValue): not installed or not declared")
    }
    if r.kind == .omlx, src.omlxSettings?.key?.isEmpty ?? true {
        throw SessionFailure(.keyUnavailable, "omlx: no auth.api_key in \(Paths.omlxSettings)")
    }
    guard b.serving else {
        let why = b.notes.last.map { " (\($0))" } ?? ""
        throw SessionFailure(.notServing, "\(r.kind.rawValue): not serving at \(b.base ?? "-")\(why)")
    }
    var omlx: OMLXSessionModels? = nil
    if r.kind == .omlx {
        do {
            omlx = try resolveOMLXSessionModels(tier: r.tier, model: r.model, overrides: r.overrides,
                                                backend: b, settings: src.omlxSettings)
        } catch let e as OMLXModelFailure {
            throw SessionFailure(.usage, e.message, candidates: b.models.map(\.id))
        } catch {
            throw SessionFailure(.usage, "\(error)")
        }
    }
    guard let p = writeProfileFile(kind: r.kind, model: r.model, statusLine: r.statusLine, omlx: omlx, source: src) else {
        throw SessionFailure(.cannotWrite, "cannot write \(Paths.profileDir(.claude))/\(r.kind.rawValue).json")
    }
    return SessionProfile(request: r, path: p.path, model: p.policy.model, tiers: omlx?.tiers, policy: p.policy,
                          codexName: nil, claudeCommand: p.command, credential: p.credential)
}

// MARK: - health check

/// Result of one POST /v1/messages round trip (`roundTrip`).
struct RoundTrip {
    var ok: Bool
    var status: Int
    var error: String?
    var elapsedMs: Int
}

/// One POST /v1/messages with `max_tokens` 4 on `model`, with the backend's request key.
/// `check <kind>` calls it for each model it tries; `local check --tool api` calls it once.
func roundTrip(_ src: SessionBackend, model: String, timeout: TimeInterval) -> RoundTrip {
    let started = Date()
    let r = probeMessages(base: src.backend.base ?? "", token: src.requestKey, model: model, timeout: timeout)
    return RoundTrip(ok: r.ok, status: r.status, error: r.error,
                     elapsedMs: Int(Date().timeIntervalSince(started) * 1000))
}

func checkBackend(_ kind: BackendKind) -> SwitchResult {
    let src = discoverForSession(kind)
    let b = src.backend
    guard b.serving, b.base != nil else {
        return SwitchResult(ok: false, message: "\(kind.rawValue): not serving")
    }
    // Probe up to 4 models (selected first). Some entries are non-chat models
    // (audio/embedding) that hang or 400 on /v1/messages.
    let cfg = Store.load()
    var tried: [String] = []
    if let sel = cfg.modelFor?[kind.rawValue] ?? b.model { tried.append(sel) }
    for m in b.models where tried.count < 4 {
        if !tried.contains(m.id) { tried.append(m.id) }
    }
    var last = RoundTrip(ok: false, status: 0, error: "no models", elapsedMs: 0)
    for m in tried {
        last = roundTrip(src, model: m, timeout: 12)
        if last.ok {
            return SwitchResult(ok: true, message: "\(b.title): OK (HTTP 200) model=\(m)")
        }
    }
    return SwitchResult(ok: false,
        message: "\(b.title): " + (last.error ?? "HTTP \(last.status)"))
}
