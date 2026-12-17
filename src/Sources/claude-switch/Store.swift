import Foundation

/// Per-backend context policy overrides. Everything left nil is derived:
/// window = min(cold re-read patience x prefill tok/s, resident KV budget / sessions,
/// model n_ctx), so a local session never grows past what the engine can keep in RAM.
struct BackendPolicy: Codable {
    var compactWindow: Int?        // nil = derive; set autoWindow true to leave Claude Code's own auto
    var autoWindow: Bool?          // true = never publish a window (warn only)
    var sessions: Int?             // how many local sessions run at once
    var coldPrefillSeconds: Int?   // how long a cold re-read may take
    var hard: Bool?                // publish as env var (beats /autocompact) not setting
    var statusLine: Bool?          // inject the resident-token status line
    var watchMenu: Bool?           // show live token load in the menu bar
}

/// A user-declared Anthropic-compatible endpoint: the address and model id typed in by hand.
/// Its key is in the Keychain (`KeychainItem.custom`). Detection is still live (GET /v1/models
/// decides "serving").
struct CustomEndpoint: Codable {
    var title: String?         // menu label, defaults to the host
    var base: String           // "http://127.0.0.1:8080", with no trailing /v1
    var model: String?         // preferred model id; nil = whatever /v1/models lists first
    /// `token`: the key as claude-switch stored it here before card k46. Only `Store.migrateTokens`
    /// reads it; it stays in the struct so a save does not drop a key the migration could not move.
    var legacyToken: String?

    init(title: String?, base: String, model: String?) {
        self.title = title
        self.base = base
        self.model = model
    }

    enum CodingKeys: String, CodingKey {
        case title, base, model
        case legacyToken = "token"
    }
}

struct StoreConfig: Codable {
    var modelFor: [String: String]?   // backend kind -> selected model id
    /// `lmstudioToken`: LM Studio's token as an earlier claude-switch kept it. Read only by
    /// `Store.migrateTokens`; the token is in the Keychain (`KeychainItem.lmstudio`).
    var legacyLmstudioToken: String?
    var language: String?             // "ko" | "en" | nil(auto)
    var policyFor: [String: BackendPolicy]?   // backend kind -> context policy
    var custom: CustomEndpoint?               // the one declared endpoint
    var savedApiKeyHelper: String?            // user's own apiKeyHelper, replaced by an older claude-switch (read only)
    var selected: String?                     // backend kind `run` starts; nil = never selected

    /// The kind `claude-switch run` starts without a <kind>.
    var selectedKind: BackendKind { selected.flatMap(BackendKind.init(rawValue:)) ?? .official }

    enum CodingKeys: String, CodingKey {
        case modelFor, language, policyFor, custom, savedApiKeyHelper, selected
        case legacyLmstudioToken = "lmstudioToken"
    }
}

enum Store {
    static func load() -> StoreConfig {
        guard let data = FileManager.default.contents(atPath: Paths.configFile),
              let cfg = try? JSONDecoder().decode(StoreConfig.self, from: data) else {
            return StoreConfig()
        }
        return cfg
    }

    @discardableResult
    static func save(_ cfg: StoreConfig) -> Bool {
        guard let data = try? JSONEncoder().encode(cfg) else { return false }
        return atomicWrite(Paths.configFile, data)
    }

    /// Moves the tokens an earlier claude-switch kept in config.json (`custom.token`,
    /// `lmstudioToken`) into the Keychain, then removes them from config.json. config.json is
    /// written only after every Keychain write succeeded, so a failure leaves it as it was and the
    /// next start tries again. Returns why it failed, nil when there was nothing to move or all moved.
    static func migrateTokens() -> String? {
        var cfg = load()
        guard cfg.custom?.legacyToken != nil || cfg.legacyLmstudioToken != nil else { return nil }
        let moves: [(KeychainItem, String?)] = [(.custom, cfg.custom?.legacyToken), (.lmstudio, cfg.legacyLmstudioToken)]
        for case let (item, token?) in moves where !token.isEmpty && !writeKeychainKey(item, token) {
            logEvent("tokens.migrate.fail", ["item": item.rawValue])
            return "cannot store the \(item.rawValue) token in the Keychain; \(Paths.configFile) still holds it"
        }
        cfg.custom?.legacyToken = nil
        cfg.legacyLmstudioToken = nil
        guard save(cfg) else {
            logEvent("tokens.migrate.fail", ["item": Paths.configFile])
            return "stored the tokens in the Keychain but cannot rewrite \(Paths.configFile) without them"
        }
        logEvent("tokens.migrate", ["items": moves.filter { $0.1?.isEmpty == false }.map { $0.0.rawValue }])
        return nil
    }

    /// Declares the custom endpoint with its key (`token` nil: none), or removes both (`c` nil).
    /// The old key goes first and the new one is written last, so the Keychain never holds a key
    /// typed for another address than the one config.json names (`backendKey`). Returns why it failed.
    static func setCustom(_ c: CustomEndpoint?, token: String?) -> String? {
        guard deleteKeychainKey(.custom) else { return "cannot remove the custom endpoint key from the Keychain" }
        var cfg = load()
        cfg.custom = c
        guard save(cfg) else { return "cannot write \(Paths.configFile)" }
        guard c != nil, let t = token, !t.isEmpty else { return nil }
        return writeKeychainKey(.custom, t) ? nil : "cannot store the custom endpoint key in the Keychain"
    }

    static func setSelected(_ kind: BackendKind) {
        var cfg = load()
        cfg.selected = kind.rawValue
        save(cfg)
    }

    static func policy(_ kind: BackendKind) -> BackendPolicy {
        return load().policyFor?[kind.rawValue] ?? BackendPolicy()
    }

    static func setPolicy(_ kind: BackendKind, _ p: BackendPolicy) {
        var cfg = load()
        var pf = cfg.policyFor ?? [:]
        pf[kind.rawValue] = p
        cfg.policyFor = pf
        save(cfg)
    }

    static func setModel(kind: String, model: String?) {
        var cfg = load()
        var mf = cfg.modelFor ?? [:]
        if let m = model, !m.isEmpty {
            mf[kind] = m
        } else {
            mf.removeValue(forKey: kind)
        }
        cfg.modelFor = mf.isEmpty ? nil : mf
        save(cfg)
    }
}
