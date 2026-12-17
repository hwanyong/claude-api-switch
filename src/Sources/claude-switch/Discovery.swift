import Foundation
import AppKit

// MARK: - Strata discovery (no public docs; instance JSONs are the source)

struct StrataInstance {
    var path: String
    var host: String
    var port: Int
    var apiKey: String
    var modelName: String
    var alias: String?
    var logPath: String?          // engine log: the source of the residency numbers
    var maxContext: Int?          // --max-context from the engine args

    /// Base URL of this instance: the address claude-switch writes for it and matches it by.
    var base: String { "http://\(host):\(port)" }
}

/// int argument value following a flag in the engine args list.
private func argInt(_ args: [String], _ flag: String) -> Int? {
    guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
    return Int(args[i + 1])
}

func strataInstances() -> [StrataInstance] {
    var out: [StrataInstance] = []
    let fm = FileManager.default
    guard let files = try? fm.contentsOfDirectory(atPath: Paths.strataInstances) else { return [] }
    for f in files where f.hasSuffix(".json") {
        let full = Paths.strataInstances + "/" + f
        guard let obj = jsonRead(full) as? [String: Any],
              let host = obj["host"] as? String,
              let port = obj["port"] as? Int else { continue }
        let args = (obj["args"] as? [String]) ?? []
        let inst = StrataInstance(path: full, host: host, port: port,
                                  apiKey: (obj["api_key"] as? String) ?? "",
                                  modelName: (obj["model_name"] as? String) ?? "",
                                  alias: nil,
                                  logPath: obj["log"] as? String,
                                  maxContext: argInt(args, "--max-context")
                                      ?? argInt(args, "--ctx-size"))
        // model_name may be "id" or have an alias list elsewhere; keep as-is.
        out.append(inst)
    }
    return out.sorted { ($0.port, $0.path) < ($1.port, $1.path) }
}

/// The instance of `insts` whose key the engine accepts, with the models it lists: the first, in
/// `insts` order, for which GET /v1/models answers 200. Strata writes a new key to a new instance
/// file at every load and removes the file at unload, so a file left behind by an engine that
/// ended without unloading keeps the `port` a later load reuses (card k51). The file whose key
/// the engine accepts is the one of the running engine; the order of the files cannot tell.
/// `discoverStrata` and `backendKey` both pick an instance with this function.
func liveStrataInstance(among insts: [StrataInstance]) -> (inst: StrataInstance, models: [ModelInfo])? {
    for inst in insts {
        let r = fetchModels(base: inst.base, token: inst.apiKey.isEmpty ? nil : inst.apiKey)
        if r.ok { return (inst, r.models) }
    }
    return nil
}

/// A token that is not a key, sent to a backend that has none. LM Studio's server accepts any
/// value; a session on a keyless strata or custom backend gets it so that Claude Code sends this
/// and no credential of another source (a global apiKeyHelper, the subscription login).
func placeholderToken(for kind: BackendKind) -> String {
    kind.rawValue
}

/// Residency numbers for the running engine (log tail + engine args). The engine is the instance
/// whose key GET /v1/models accepts (`liveStrataInstance`), the one `discoverStrata` picks; a
/// file left behind by an engine that ended has no live engine and its log is not read.
func strataResidency() -> Residency? {
    guard let (inst, _) = liveStrataInstance(among: strataInstances()), let log = inst.logPath else { return nil }
    return strataResidency(logPath: log, maxContext: inst.maxContext)
}

func discoverStrata() -> Backend {
    var b = Backend(kind: .strata, title: T("menu.strata"))
    let insts = strataInstances()
    b.present = !insts.isEmpty
    if let (inst, models) = liveStrataInstance(among: insts) {
        b.serving = true
        b.base = inst.base
        b.token = inst.apiKey
        b.models = models
        // prefer model listed in instance file, else first
        let hit = models.first { $0.id == inst.modelName || $0.aliases.contains(inst.modelName) }
        b.model = hit?.id ?? (inst.modelName.isEmpty ? models.first?.id : inst.modelName)
        if let ctx = hit?.ctx { b.notes.append("ctx \(ctx)") }
    }
    if b.present && !b.serving {
        b.notes.append(T("note.strata.down"))
        if let inst = insts.first { b.base = inst.base }
    }
    return b
}

// MARK: - declared endpoint (address, key and model typed in by the user)

/// The endpoint declared with `custom set` or the menu item. Detection stays live:
/// GET /v1/models decides "serving", and its meta.n_ctx decides the model window.
func discoverCustom(cfg: StoreConfig) -> Backend {
    var b = Backend(kind: .custom, title: T("menu.custom"))
    guard let c = cfg.custom, !c.base.isEmpty else { return b }
    let base = c.base.hasSuffix("/") ? String(c.base.dropLast()) : c.base
    let token = readKeychainKey(.custom)
    b.present = true
    b.base = base
    b.token = token
    if let t = c.title, !t.isEmpty { b.title = t }
    else if let host = URL(string: base)?.host { b.title = host }

    let r = fetchModels(base: base, token: token)
    guard r.ok else {
        b.notes.append(r.error ?? "http not ok")
        return b
    }
    b.serving = true
    b.models = r.models
    let sel = cfg.modelFor?["custom"] ?? c.model
    let hit = r.models.first { m in m.id == sel || (sel != nil && m.aliases.contains(sel!)) }
    b.model = hit?.id ?? sel ?? r.models.first?.id
    if let ctx = hit?.ctx { b.notes.append("ctx \(ctx)") }
    return b
}

// MARK: - oMLX discovery (~/.omlx/settings.json is the source; oMLX owns every value)

struct OMLXSettings {
    var base: String
    var key: String?
    var mode: String?
    var opusModel: String?
    var sonnetModel: String?
    var haikuModel: String?
    /// `integrations.codex_model`: the model oMLX's own Codex launcher uses.
    var codexModel: String?
    /// `scheduler.max_concurrent_requests`.
    var maxConcurrentRequests: Int?
    /// `memory.memory_guard_custom_ceiling_gb`: 0 means oMLX computes the ceiling itself.
    var customCeilingGB: Double?
    /// `auth.skip_api_key_verification`: true means oMLX accepts requests without the key.
    var skipsKeyVerification: Bool?

    var tierModels: [String] {
        [opusModel, sonnetModel, haikuModel].compactMap { $0 }.filter { !$0.isEmpty }
    }
}

/// Address a client connects to, by the rule of `omlx-cli launch`: the first address of a
/// comma-separated bind list; 127.0.0.1 when that is empty or a wildcard, or TLS is on.
private func omlxConnectBase(host: String?, port: Int, tlsEnabled: Bool) -> String {
    let first = (host ?? "").split(separator: ",")
        .map { $0.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty } ?? ""
    let wildcard = first.isEmpty || first == "0.0.0.0" || first == "::"
    let connect = (tlsEnabled || wildcard) ? "127.0.0.1" : first
    let bracketed = (connect.contains(":") && !connect.hasPrefix("[")) ? "[\(connect)]" : connect
    return "http://\(bracketed):\(port)"
}

/// Reads oMLX's settings.json at each use (decision Q1: no copy is stored). A read that
/// does not parse is tried once more, since oMLX replaces the file when it saves.
func readOMLXSettings() -> OMLXSettings? {
    let path = Paths.omlxSettings
    guard let obj = (jsonRead(path) ?? jsonRead(path)) as? [String: Any] else { return nil }
    let server = obj["server"] as? [String: Any] ?? [:]
    let tls = obj["tls"] as? [String: Any] ?? [:]
    let auth = obj["auth"] as? [String: Any] ?? [:]
    let cc = obj["claude_code"] as? [String: Any] ?? [:]
    let integrations = obj["integrations"] as? [String: Any] ?? [:]
    let scheduler = obj["scheduler"] as? [String: Any] ?? [:]
    let memory = obj["memory"] as? [String: Any] ?? [:]
    return OMLXSettings(
        base: omlxConnectBase(host: server["host"] as? String,
                              port: server["port"] as? Int ?? 8000,
                              tlsEnabled: tls["enabled"] as? Bool ?? false),
        key: auth["api_key"] as? String,
        mode: cc["mode"] as? String,
        opusModel: cc["opus_model"] as? String,
        sonnetModel: cc["sonnet_model"] as? String,
        haikuModel: cc["haiku_model"] as? String,
        codexModel: integrations["codex_model"] as? String,
        maxConcurrentRequests: scheduler["max_concurrent_requests"] as? Int,
        customCeilingGB: (memory["memory_guard_custom_ceiling_gb"] as? NSNumber)?.doubleValue,
        skipsKeyVerification: auth["skip_api_key_verification"] as? Bool)
}

/// `default_model` of GET /health (needs no key): the model oMLX serves when a request names none.
func fetchOMLXDefaultModel(base: String) -> String? {
    let r = httpRequest(base + "/health", timeout: 2)
    guard r.status == 200,
          let obj = try? JSONSerialization.jsonObject(with: r.data) as? [String: Any],
          let m = obj["default_model"] as? String, !m.isEmpty else { return nil }
    return m
}

/// `serving` needs both GET /health (no key) and GET /v1/models/status with the key.
/// The key is not kept in `Backend`: a caller that sends a request takes it from `s`, the
/// settings it read once and passes here (docs/04 4.5, one read per run).
func discoverOMLX(_ s: OMLXSettings? = readOMLXSettings()) -> Backend {
    var b = Backend(kind: .omlx, title: T("menu.omlx"))
    let fm = FileManager.default
    b.present = fm.fileExists(atPath: Paths.omlxSettings) || fm.fileExists(atPath: Paths.omlxApp)
    guard b.present else { return b }
    // Without a readable settings.json the address below is oMLX's default port, and the key
    // is unknown, not absent: that case gets its own note instead of `note.omlx.nokey`.
    if s == nil { b.notes.append(T("note.omlx.nosettings")) }
    let base = s?.base ?? "http://127.0.0.1:8000"
    b.base = base
    if let mode = s?.mode, mode != "local" { b.notes.append("claude_code.mode \(mode)") }

    guard httpRequest(base + "/health", timeout: 2).status == 200 else {
        b.notes.append(T("note.omlx.down"))
        return b
    }
    guard let s else { return b }
    guard let key = s.key, !key.isEmpty else {
        b.notes.append(T("note.omlx.nokey"))
        return b
    }
    let r = fetchOMLXModelStatus(base: base, token: key)
    guard r.status == 200 else {
        b.notes.append(r.status == 401 ? "401" : (r.error ?? "http \(r.status)"))
        return b
    }
    b.serving = true
    b.models = r.models
    b.model = s.opusModel.flatMap { $0.isEmpty ? nil : $0 } ?? r.models.first?.id
    return b
}

// MARK: - oMLX session models (docs/04 4.3.2)

enum OMLXTier: String, CaseIterable {
    case opus, sonnet, haiku
}

struct OMLXModelFailure: Error { let message: String }

/// The main model of one oMLX session and the model of each tier.
struct OMLXSessionModels {
    var main: String
    var tiers: TierModels

    /// Every model the session can request; the context window is the smallest of theirs.
    var ids: [String] { [main, tiers.opus, tiers.sonnet, tiers.haiku] }
}

/// Tiers come from `claude_code.*` of oMLX's settings.json at each call (decision Q1);
/// `overrides` replace one tier for this call only. An empty tier takes the main model,
/// as `omlx-cli launch claude` does. Every model must be listed by /v1/models/status:
/// oMLX answers an unknown `model` with 404, so the session would fail on that tier.
/// `s` is the caller's read of oMLX's settings.json.
func resolveOMLXSessionModels(tier: OMLXTier, model: String?, overrides: [OMLXTier: String],
                              backend b: Backend,
                              settings s: OMLXSettings? = readOMLXSettings()) throws -> OMLXSessionModels {
    let configured: [OMLXTier: String?] = [.opus: s?.opusModel, .sonnet: s?.sonnetModel, .haiku: s?.haikuModel]
    func tierModel(_ t: OMLXTier) -> String? {
        let v = overrides[t] ?? (configured[t] ?? nil)
        return (v?.isEmpty == false) ? v : nil
    }
    guard let main = model.flatMap({ $0.isEmpty ? nil : $0 }) ?? tierModel(tier) ?? b.model else {
        throw OMLXModelFailure(message: "omlx: no model: claude_code.\(tier.rawValue)_model is empty and /v1/models/status lists none")
    }
    let models = OMLXSessionModels(main: main, tiers: TierModels(
        opus: tierModel(.opus) ?? main,
        sonnet: tierModel(.sonnet) ?? main,
        haiku: tierModel(.haiku) ?? main))
    let listed = Set(b.models.map(\.id))
    let named: [(String, String)] = [("main", models.main), ("opus", models.tiers.opus),
                                     ("sonnet", models.tiers.sonnet), ("haiku", models.tiers.haiku)]
    let unknown = named.filter { !listed.contains($0.1) }
    guard unknown.isEmpty else {
        let what = unknown.map { "\($0.0)=\($0.1)" }.joined(separator: ", ")
        throw OMLXModelFailure(message: "omlx: not listed by /v1/models/status: \(what). Candidates: "
                               + b.models.map(\.id).joined(separator: ", "))
    }
    return models
}

// MARK: - oMLX residency (docs/04 4.3.5)

/// Bytes of KV cache per token from the last `KV override N KB/tok` line of oMLX's log.
/// No HTTP endpoint reports this number.
func omlxKVBytesPerToken(logPath: String) -> Double? {
    guard let text = tailText(logPath),
          let kb = regexMatches(text, "KV override ([\\d.]+) KB/tok").last.flatMap({ Double($0.first ?? "") })
    else { return nil }
    return kb * 1024
}

/// `capMib` is (`final_ceiling` - `current_model_memory`) of GET /health: the memory left to
/// KV caches under oMLX's ceiling at this moment. `prefillTps` is `avg_prefill_tps` of
/// GET /api/status (needs `key`). oMLX reports no slot, parked or eviction counters.
func omlxResidency(base: String, maxContext: Int?, key: String?) -> Residency {
    let logPath = Paths.omlxHome + "/logs/server.log"
    var r = Residency(logPath: logPath, engineMaxContext: maxContext)
    r.sampledAt = Date()
    r.bytesPerToken = omlxKVBytesPerToken(logPath: logPath)
    let health = httpRequest(base + "/health", timeout: 2)
    if health.status == 200,
       let obj = try? JSONSerialization.jsonObject(with: health.data) as? [String: Any],
       let pool = obj["engine_pool"] as? [String: Any],
       let ceiling = (pool["final_ceiling"] as? NSNumber)?.int64Value,
       let used = (pool["current_model_memory"] as? NSNumber)?.int64Value {
        r.capMib = Int(max(0, ceiling - used) / (1024 * 1024))
    }
    guard let key, !key.isEmpty else { return r }
    let status = httpRequest(base + "/api/status", headers: ["Authorization": "Bearer \(key)"], timeout: 2)
    if status.status == 200,
       let obj = try? JSONSerialization.jsonObject(with: status.data) as? [String: Any],
       let tps = (obj["avg_prefill_tps"] as? NSNumber)?.doubleValue, tps > 0 {
        r.prefillTps = tps
    }
    return r
}

// MARK: - Console API key discovery (Keychain + GET /v1/models with TTL cache)

private struct ConsoleCacheEntry {
    var at: Date
    var base: String
    var keyMask: String
    var ok: Bool
    var models: [ModelInfo]
    var error: String?
}

private let consoleCacheLock = NSLock()
private var consoleCache: ConsoleCacheEntry? = nil

func invalidateConsoleCache() {
    consoleCacheLock.lock()
    consoleCache = nil
    consoleCacheLock.unlock()
}

func discoverConsole(cfg: StoreConfig, forceRefresh: Bool = false) -> Backend {
    var b = Backend(kind: .console, title: T("menu.console"))
    guard let key = readKeychainKey(.console), !key.isEmpty else { return b }
    let base = Paths.consoleBase.hasSuffix("/") ? String(Paths.consoleBase.dropLast()) : Paths.consoleBase
    b.present = true
    b.base = base
    b.token = key

    let mask = maskSecret(key)
    var cached: ConsoleCacheEntry? = nil
    if !forceRefresh {
        consoleCacheLock.lock()
        if let c = consoleCache, c.base == base, c.keyMask == mask,
           Date().timeIntervalSince(c.at) < 600 {
            cached = c
        }
        consoleCacheLock.unlock()
    }

    let ok: Bool
    let models: [ModelInfo]
    let err: String?
    if let c = cached {
        ok = c.ok; models = c.models; err = c.error
    } else {
        let r = fetchModels(base: base, token: key)
        ok = r.ok; models = r.models; err = r.error
        consoleCacheLock.lock()
        consoleCache = ConsoleCacheEntry(at: Date(), base: base, keyMask: mask,
                                         ok: ok, models: models, error: err)
        consoleCacheLock.unlock()
    }

    guard ok else {
        b.notes.append(err ?? "http not ok")
        return b
    }
    b.serving = true
    b.models = models
    let sel = cfg.modelFor?["console"]
    if let sel = sel, !sel.isEmpty {
        let hit = models.first { $0.id == sel || $0.aliases.contains(sel) }
        b.model = hit?.id ?? sel
        if let ctx = hit?.ctx { b.notes.append("ctx \(ctx)") }
    }
    return b
}

func discoverHybrid(cfg: StoreConfig, consoleBackend: Backend? = nil) -> Backend {
    let con = consoleBackend ?? discoverConsole(cfg: cfg)
    var b = Backend(kind: .hybrid, title: T("menu.hybrid"))
    b.present = con.present
    b.serving = con.serving
    b.base = con.base
    b.token = con.token
    b.models = con.models
    b.notes = con.notes
    let sel = cfg.modelFor?["hybrid"] ?? cfg.modelFor?["console"]
    if let sel = sel, !sel.isEmpty {
        let hit = con.models.first { $0.id == sel || $0.aliases.contains(sel) }
        b.model = hit?.id ?? sel
    }
    return b
}

// MARK: - LM Studio (Bionic) discovery

func findLmsBinary() -> String? {
    let fm = FileManager.default
    if fm.isExecutableFile(atPath: Paths.lmsBin) { return Paths.lmsBin }
    for p in ["/usr/local/bin/lms", "/opt/homebrew/bin/lms"] where fm.isExecutableFile(atPath: p) {
        return p
    }
    return nil
}

func lmAppExists() -> Bool {
    FileManager.default.fileExists(atPath: "/Applications/Bionic.app") ||
    FileManager.default.fileExists(atPath: "/Applications/LM Studio.app")
}

/// Port from `lms server status`, if running.
func lmStatusPort() -> Int? {
    guard let lms = findLmsBinary() else { return nil }
    let r = runProcess(lms, ["server", "status"], timeout: 10)
    let text = r.out + " " + r.err
    if let re = try? NSRegularExpression(pattern: #"port\s+(\d+)"#, options: [.caseInsensitive]) {
        if let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
           let rng = Range(m.range(at: 1), in: text),
           let port = Int(text[rng]) {
            return port
        }
    }
    return nil
}

func lmConfigPort() -> Int? {
    guard let obj = jsonRead(Paths.lmServerConfig) as? [String: Any],
          let p = obj["port"] as? Int else { return nil }
    return p
}

/// The ports LM Studio's server may listen on, in the order discovery tries them: the one
/// `lms server status` reports, the one of its server config, then 1234.
func lmPortCandidates() -> [Int] {
    var ports: [Int] = []
    if let p = lmStatusPort() { ports.append(p) }
    if let p = lmConfigPort(), !ports.contains(p) { ports.append(p) }
    if !ports.contains(1234) { ports.append(1234) }
    return ports
}

func discoverLMStudio(cfg: StoreConfig) -> Backend {
    var b = Backend(kind: .lmstudio, title: T("menu.lmstudio"))
    b.present = lmAppExists() || findLmsBinary() != nil
    let ports = lmPortCandidates()
    let token = readKeychainKey(.lmstudio) ?? placeholderToken(for: .lmstudio)
    for port in ports {
        let base = "http://127.0.0.1:\(port)"
        let r = fetchModels(base: base, token: token)
        if r.ok {
            b.serving = true
            b.base = base
            b.token = token
            let windows = fetchLMStudioWindows(base: base, token: token)
            b.models = r.models.map { m in
                var m = m
                if m.ctx == nil { m.ctx = windows[m.id] }
                return m
            }
            b.model = cfg.modelFor?["lmstudio"] ?? r.models.first?.id
            break
        }
    }
    if !b.serving, let p = ports.first { b.base = "http://127.0.0.1:\(p)" }
    return b
}

func startLMStudioServer(waitSeconds: TimeInterval = 25) -> Bool {
    guard let lms = findLmsBinary() else { return false }
    _ = runProcess(lms, ["server", "start"], timeout: 30)
    let deadline = Date().addingTimeInterval(waitSeconds)
    while Date() < deadline {
        if let port = lmStatusPort() {
            if fetchModels(base: "http://127.0.0.1:\(port)", token: placeholderToken(for: .lmstudio)).ok { return true }
        }
        for p in [lmConfigPort(), 1234] {
            if let p = p, fetchModels(base: "http://127.0.0.1:\(p)", token: placeholderToken(for: .lmstudio)).ok { return true }
        }
        Thread.sleep(forTimeInterval: 1.0)
    }
    return false
}

func stopLMStudioServer() {
    guard let lms = findLmsBinary() else { return }
    _ = runProcess(lms, ["server", "stop"], timeout: 15)
}

func launchStrataApp() -> Bool {
    let url = URL(fileURLWithPath: "/Applications/Strata.app")
    guard FileManager.default.fileExists(atPath: url.path) else { return false }
    NSWorkspace.shared.openApplication(at: url,
        configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
    return true
}

/// Wait until Strata endpoint answers (model already loaded), or timeout.
func waitForStrataServing(timeout: TimeInterval = 30) -> Backend? {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        let b = discoverStrata()
        if b.serving { return b }
        Thread.sleep(forTimeInterval: 1.0)
    }
    return nil
}
