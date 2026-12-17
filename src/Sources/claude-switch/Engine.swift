import Foundation

struct SwitchResult {
    var ok: Bool
    var message: String
}

// MARK: - status

func gatherStatus() -> StatusInfo {
    let cfg = Store.load()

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

    st.selected = selectedBackend(cfg: cfg, discovered: st.backends)
    st.current = globalSelection(cfg: cfg, discovered: [omx, str, lm])
    st.leftovers = GlobalSettings.leftovers()
    return st
}

/// The model id stored for `kind`; hybrid falls back to the console one.
private func storedModel(_ kind: BackendKind, cfg: StoreConfig) -> String? {
    let own = cfg.modelFor?[kind.rawValue]
    return kind == .hybrid ? own ?? cfg.modelFor?["console"] : own
}

/// The backend `claude-switch run` starts: the kind stored by `selectBackend`, with the model and
/// base URL of its entry in `discovered` (nil for a kind the caller did not discover).
/// `gatherStatus` and `local status` both call it.
func selectedBackend(cfg: StoreConfig, discovered: [Backend]) -> BackendSelection {
    let kind = cfg.selectedKind
    let b = discovered.first { $0.kind == kind }
    return BackendSelection(kind: kind, model: storedModel(kind, cfg: cfg) ?? b?.model, base: b?.base)
}

/// The backend, model and base URL that `claude` without options uses, from the global
/// settings.json and .claude.json: what the user wrote there, or what an older claude-switch left.
/// `gatherStatus` and `local status` both call it; `discovered` are the backends the caller
/// already discovered (`backendKind`). Reads local files only: no request is sent.
func globalSelection(cfg: StoreConfig, discovered: [Backend]) -> BackendSelection {
    let env = GlobalSettings.currentEnv()
    let kind = backendKind(env: env, managedApiKeyHelper: GlobalSettings.currentHasManagedApiKeyHelper(),
                           managedMcpServer: GlobalSettings.currentHasManagedMcpServer(),
                           discovered: discovered)
    let model = kind == .hybrid ? storedModel(kind, cfg: cfg) : env[ENV_MODEL]
    return BackendSelection(kind: kind, model: model, base: env[ENV_BASE])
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

/// The one place that decides a session's credential, for the session profile and the Codex
/// profile. `endpoint` is the base URL the session sends requests to, as
/// written next to the helper (`ANTHROPIC_BASE_URL`, Codex's `base_url`); `discoveredToken` is
/// the key the backend's discovery used (`Backend.token`).
/// - console: the managed helper `keychain-key` (`endpoint` is not passed to it).
/// - omlx: the managed helper `backend-key omlx --for <endpoint>`.
/// - strata, custom, lmstudio with a key: the managed helper `backend-key <kind> --for <endpoint>`;
///   the key stays where it is kept (Strata's instance file; the Keychain for custom and LM Studio,
///   card k46), and `backend-key` prints it only while that kind is still configured with
///   `endpoint` (card k30).
/// - strata, custom, lmstudio without a key: the placeholder token, so no credential of another
///   source is sent to that server (card k26 c8). LM Studio's discovery reports the placeholder
///   as its token when none is stored.
/// - official, hybrid: neither (subscription login).
/// A session profile writes a nil helper as "": a profile without the key inherits the global
/// apiKeyHelper (one an older claude-switch left there would send the Console key to the session's
/// server, and a hybrid session would pay with it instead of the subscription). Card k26 ran Claude Code 2.1.346:
/// "" sent no x-api-key, the same as no helper anywhere.
func sessionCredential(_ kind: BackendKind, endpoint: String, discoveredToken: String?) -> SessionCredential {
    let hasKey = discoveredToken?.isEmpty == false && discoveredToken != placeholderToken(for: kind)
    let backendKeyHelper = [selfExe(), BACKEND_KEY_HELPER_ARG, kind.rawValue, BACKEND_KEY_FOR_ARG, endpoint]
    switch kind {
    case .console:
        return SessionCredential(helper: consoleKeyHelper(), token: nil)
    case .omlx:
        return SessionCredential(helper: backendKeyHelper, token: nil)
    case .strata, .custom, .lmstudio:
        guard hasKey else { return SessionCredential(helper: nil, token: placeholderToken(for: kind)) }
        return SessionCredential(helper: backendKeyHelper, token: nil)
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
/// to console sessions; `ask`'s profile writes it too.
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
    cmds.append("claude-switch run \(kind.rawValue)")
    return cmds.joined(separator: " | ") + " (if settings.json holds this helper, claude-switch status shows how to remove it)"
}

/// Key printed by `backend-key <kind> --for <endpoint>`. Each source is a local file, read at
/// each call (docs/04 4.3.3), and the key is given only while that source still names
/// `endpoint` (`endpointMatches`), so a key the user changed together with the address is not
/// sent to the address a profile was written for (card k30):
/// - omlx: `auth.api_key` of `~/.omlx/settings.json`, when its connect address is `endpoint`.
/// - strata: `api_key` of the instance file whose `http://host:port` is `endpoint`; when several
///   files name it, the one whose key the engine accepts (`liveStrataInstance`, card k51).
/// - custom: the Keychain item `ClaudeAPISwitch.custom` (`custom set --token`), when the base URL
///   declared with `custom set` is `endpoint`.
/// - lmstudio: the Keychain item `ClaudeAPISwitch.lmstudio`, when `endpoint` is
///   `http://127.0.0.1:<port>` of a port LM Studio's discovery tries (`lmPortCandidates`).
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
        let named = insts.filter { endpointMatches(endpoint, base: $0.base) }
        guard let first = named.first else {
            throw mismatch(insts.isEmpty ? "no instance file" : insts.map(\.base).joined(separator: ", "))
        }
        // One file names the key without a request. Several files for the address (a file left
        // by an engine that did not unload) are told apart by the engine, as `discoverStrata` does.
        key = named.count == 1 ? first.apiKey : (liveStrataInstance(among: named)?.inst ?? first).apiKey
    case .custom:
        guard let c = Store.load().custom, !c.base.isEmpty else { throw mismatch("not declared") }
        guard endpointMatches(endpoint, base: c.base) else { throw mismatch(c.base) }
        key = readKeychainKey(.custom)
    case .lmstudio:
        let bases = lmPortCandidates().map { "http://127.0.0.1:\($0)" }
        guard bases.contains(where: { endpointMatches(endpoint, base: $0) }) else {
            throw mismatch(bases.joined(separator: ", "))
        }
        key = readKeychainKey(.lmstudio)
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
    let doc = GlobalSettings.readDoc()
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
    let doc = GlobalSettings.readDoc()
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

// MARK: - selecting a backend

/// Starts the server of a kind claude-switch can start and waits until it answers. False for
/// every other kind (a declared endpoint and oMLX are started by the user) and on a timeout.
private func startServer(_ kind: BackendKind) -> Bool {
    switch kind {
    case .lmstudio: return startLMStudioServer()
    case .strata: return launchStrataApp() && waitForStrataServing(timeout: 30) != nil
    default: return false
    }
}

private func notServingNote(_ b: Backend) -> String {
    switch b.kind {
    case .console, .hybrid: return T(b.present ? "note.console.down" : "note.console.nokey")
    case .lmstudio: return T("note.lm.startfail")
    case .strata: return T("note.strata.down")
    case .omlx: return b.notes.last ?? T("note.omlx.down")
    default: return T("note.custom.down")
    }
}

/// Stores the model a selection named. Console and hybrid keep their stored model unless one is
/// requested ("auto" clears it); the other kinds store the model the profile was written with.
/// oMLX's tiers are read from oMLX's settings.json and not stored (decision Q1).
private func storeSelectedModel(_ kind: BackendKind, requested: String?, written: String?) {
    switch kind {
    case .omlx:
        return
    case .console, .hybrid:
        guard let requested else { return }
        Store.setModel(kind: kind.rawValue, model: isAutoModel(requested) ? nil : requested)
    default:
        Store.setModel(kind: kind.rawValue, model: written)
    }
}

/// True for a `--model` value that names no model.
private func isAutoModel(_ model: String) -> Bool {
    ["", "auto", "default"].contains(model)
}

/// Selects the backend `claude-switch run` starts (docs/05 5.4): checks that it serves, writes its
/// session profile, then stores the kind. A failure leaves the stored selection as it was. Claude
/// Code's global files are not written, so a running session and plain `claude` keep their backend.
func selectBackend(_ kind: BackendKind, model: String? = nil, autoStart: Bool = true) -> SwitchResult {
    logEvent("switch.start", ["to": kind.rawValue, "model": model ?? ""])
    let refuse = { (message: String) in
        logEvent("switch.fail", ["to": kind.rawValue, "error": message])
        return SwitchResult(ok: false, message: message)
    }
    if kind == .unknown { return refuse("unsupported target: \(kind.rawValue)") }
    if kind == .official {
        let warning = GlobalSettings.leftovers().changesBackend ? "\n⚠ " + T("switch.official.leftover") : ""
        return storeSelection(Backend(kind: kind, title: T("menu.official")), warning: warning)
    }

    let explicit = model.flatMap { kind == .omlx && isAutoModel($0) ? nil : $0 }
    if kind == .omlx, let explicit { return refuse(T("switch.omlx.nomodel") + " " + explicit) }
    // The Console key is checked against the server now, not against the last 10 minutes' answer.
    if kind == .console || kind == .hybrid { invalidateConsoleCache() }
    var src = discoverForSession(kind)
    if !src.backend.serving, autoStart, startServer(kind) { src = discoverForSession(kind) }
    guard src.backend.serving else { return refuse(notServingNote(src.backend)) }

    let profile: SessionProfile
    do throws(SessionFailure) {
        profile = try writeSessionProfile(SessionRequest(kind: kind, model: explicit), source: src)
    } catch let e {
        return refuse(e.message)
    }
    storeSelectedModel(kind, requested: explicit, written: profile.model)
    var warning = ""
    if let ctx = src.backend.models.first(where: { $0.id == profile.model })?.ctx, ctx < 25000 {
        warning += "  ⚠ ctx \(ctx) < 25k"
    }
    let warnings = profile.policy?.warnings ?? []
    if let worst = warnings.first(where: { $0.level == .danger }) ?? warnings.first(where: { $0.level == .caution }) {
        warning += "\n⚠ " + worst.text
    }
    return storeSelection(src.backend, warning: warning, tiers: profile.tiers)
}

/// Stores `b.kind` as the selection and reports it with the command that uses it. The first
/// selection also says what it does not change and how to make `claude` follow it.
/// `tiers` are the tier models the session profile requests (oMLX); when they differ the
/// notice names each tier's model, as the session requests it (card k54).
private func storeSelection(_ b: Backend, warning: String, tiers: TierModels? = nil) -> SwitchResult {
    let isFirst = Store.load().selected == nil
    Store.setSelected(b.kind)
    let cfg = Store.load()
    guard cfg.selectedKind == b.kind else {
        return SwitchResult(ok: false, message: "cannot write \(Paths.configFile)")
    }
    let chosen = selectedBackend(cfg: cfg, discovered: [b])
    logEvent("switch.ok", ["to": b.kind.rawValue, "base": b.base ?? "", "model": chosen.model ?? ""])
    var model = b.kind == .official ? "" : " · \(chosen.model ?? "auto")"
    if let t = tiers, Set([t.opus, t.sonnet, t.haiku]).count > 1 {
        model = " · opus=\(t.opus), sonnet=\(t.sonnet), haiku=\(t.haiku)"
    }
    let next = T("switch.run") + (isFirst ? "\n" + T("switch.first") : "")
    return SwitchResult(ok: true, message: T("switch.ok") + " → \(b.title)" + model + warning + "\n" + next)
}

/// `console clear` and the menu item: a selection that needs the key goes back to official.
func clearConsoleKey() {
    if [.console, .hybrid].contains(Store.load().selectedKind) { _ = selectBackend(.official) }
    deleteKeychainKey(.console)
    Store.setModel(kind: "console", model: nil)
    Store.setModel(kind: "hybrid", model: nil)
    invalidateConsoleCache()
    logEvent("console.clear")
}

// MARK: - session launcher profile file

/// Variables `omlx-cli launch claude` sets that only the oMLX session profile carries
/// (docs/04 4.3.6). They are not in MANAGED_KEYS, so the other kinds' profiles do not name them.
private let OMLX_PROFILE_ENV: [String: String] = [
    "API_TIMEOUT_MS": "3000000",
    "CLAUDE_CODE_AUTO_MODE_SERVER": "0"
]

/// Writes <AppSupport>/profiles/claude/<kind>.json (`Paths.profileDir`), a full Claude Code settings file:
/// env block + the context policy (autoCompactWindow / window env) + the resident
/// token status line. Returns (path, options, policy, credential); `options` are the arguments
/// that make `claude` use it. `--mcp-config` takes every following word up to the next option as a
/// file name, so it comes before `--settings` and a prompt can follow (docs/05 5.3.3).
/// `omlx` carries the tier models resolved by the caller; without it the tiers of oMLX's
/// settings.json are used, and an unknown tier model stops the write.
/// `source`: the caller's discovery; without it the backend is discovered here.
func writeProfileFile(kind: BackendKind, model: String?, statusLine: Bool? = nil,
                      omlx: OMLXSessionModels? = nil,
                      source: SessionBackend? = nil)
    -> (path: String, options: [String], policy: ContextPolicy, credential: SessionCredential)? {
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
    var mcpOptions: [String] = []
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
        guard jsonWrite(mcpPath, mcpDoc) else { return nil }
        mcpOptions = ["--mcp-config", mcpPath]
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
    // Owner-only from the first byte (`atomicWrite`).
    guard jsonWrite(path, doc) else { return nil }
    logEvent("profile.write", ["kind": kind.rawValue, "model": sel ?? "",
                               "compact_window": pol.compactWindow ?? 0,
                               "model_window": pol.modelWindow ?? 0,
                               "resident_tokens": pol.resident?.budgetTokens ?? 0,
                               "statusline": wantLine])
    return (path, mcpOptions + ["--settings", path], pol, cred)
}

/// `claude` with the options of `writeProfileFile` as one line to paste: file names in double quotes.
func claudeCommandLine(_ options: [String]) -> String {
    (["claude"] + options.map { $0.hasPrefix("--") ? $0 : "\"\($0)\"" }).joined(separator: " ")
}

// MARK: - session profile (shared by `profile`, `run`, `local command` and `local run`, docs/04 4.5.1)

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
    /// The arguments that make `claude` use the profile. Claude Code only; empty for Codex.
    let claudeOptions: [String]
    /// The credential the profile was written with (`sessionCredential`).
    let credential: SessionCredential
}

/// The failure of a backend whose app, instance file or declaration is not found.
func absentFailure(_ b: Backend) -> SessionFailure {
    SessionFailure(.absent, "\(b.kind.rawValue): not installed or not declared")
}

/// The failure of a backend that is present but did not answer, with the last discovery note.
func notServingFailure(_ b: Backend) -> SessionFailure {
    let why = b.notes.last.map { " (\($0))" } ?? ""
    return SessionFailure(.notServing, "\(b.kind.rawValue): not serving at \(b.base ?? "-")\(why)")
}

/// Writes the profile of `r` from one discovery `src`. Checks run before anything is written:
/// the tool is offered on the kind, the backend is present, oMLX's key can be read, the
/// backend serves, and every requested model is listed.
func writeSessionProfile(_ r: SessionRequest, source src: SessionBackend) throws(SessionFailure) -> SessionProfile {
    if r.tool == .codex {
        let p = try writeCodexProfile(kind: r.kind, model: r.model, source: src)
        return SessionProfile(request: r, path: p.path, model: p.model, tiers: nil, policy: nil,
                              codexName: p.name, claudeOptions: [], credential: p.credential)
    }
    let b = src.backend
    guard b.present else { throw absentFailure(b) }
    if r.kind == .omlx, src.omlxSettings?.key?.isEmpty ?? true {
        throw SessionFailure(.keyUnavailable, "omlx: no auth.api_key in \(Paths.omlxSettings)")
    }
    guard b.serving else { throw notServingFailure(b) }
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
                          codexName: nil, claudeOptions: p.options, credential: p.credential)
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

/// `check <kind>`: up to four round trips on one discovery `src`. A backend that is absent or
/// does not serve is a failure, not a round trip.
func checkBackend(_ src: SessionBackend) throws(SessionFailure) -> SwitchResult {
    let b = src.backend
    let kind = b.kind
    guard b.present else { throw absentFailure(b) }
    guard b.serving, b.base != nil else { throw notServingFailure(b) }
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
