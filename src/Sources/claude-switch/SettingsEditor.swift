import Foundation

struct SettingsFailure: Error { let message: String }

/// Read-modify-write of ~/.claude/settings.json "env" block (and managed apiKeyHelper).
/// Never touches any other key. Backups + atomic replace + verify + rollback.
let MANAGED_KEY_HELPER_ARG = "keychain-key"
/// `backend-key <kind> --for <base URL>`: the key of a backend, read from that backend's own
/// files, printed only for the base URL the backend is configured with now (`backendKey`).
let BACKEND_KEY_HELPER_ARG = "backend-key"
let BACKEND_KEY_FOR_ARG = "--for"

/// True for an apiKeyHelper that claude-switch wrote (`apiKeyHelperLine`): a quoted
/// executable followed by `keychain-key`, by `backend-key <kind> --for <base URL>` (the URL one shell word), or by
/// `backend-key <kind>`, the form claude-switch wrote before card k30. That form is still
/// claude-switch's: `backend-key` refuses it, and treating it as the user's own would save it
/// in Store and put it back after `switch console`.
/// Any other value is the user's own and is kept in Store while claude-switch owns the key.
func isManagedApiKeyHelper(_ v: Any?) -> Bool {
    guard let s = v as? String, s.hasPrefix("\"") else { return false }
    let afterOpen = s.dropFirst()
    guard let close = afterOpen.firstIndex(of: "\"") else { return false }
    let args = afterOpen[afterOpen.index(after: close)...]
        .split(separator: " ", maxSplits: 3).map(String.init)
    if args == [MANAGED_KEY_HELPER_ARG] { return true }
    guard args.count == 2 || args.count == 4,
          args[0] == BACKEND_KEY_HELPER_ARG, BackendKind(rawValue: args[1]) != nil else { return false }
    return args.count == 2 || (args[2] == BACKEND_KEY_FOR_ARG && !args[3].isEmpty)
}

func isManagedMcpServerEntry(_ v: Any?) -> Bool {
    guard let d = v as? [String: Any], let args = d["args"] as? [String] else { return false }
    return args.contains(MANAGED_MCP_ARG)
}

final class SettingsEditor {
    let path: String

    init(path: String = Paths.settings) { self.path = path }

    // MARK: locking

    private func withLock<T>(_ body: () throws -> T) throws -> T {
        ensureDir(Paths.claudeDir)
        let fd = open(Paths.lockFile, O_CREAT | O_RDWR, 0o600)
        if fd < 0 { throw SettingsFailure(message: "cannot open lock file") }
        flock(fd, LOCK_EX)
        defer { flock(fd, LOCK_UN); close(fd) }
        return try body()
    }

    // MARK: read

    func readDoc() throws -> [String: Any] {
        guard FileManager.default.fileExists(atPath: path) else {
            return [:]
        }
        guard let data = FileManager.default.contents(atPath: path) else {
            throw SettingsFailure(message: "cannot read \(path)")
        }
        // Empty file tolerated; malformed JSON is refused (no writes ever).
        if String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == true { return [:] }
        guard let obj = try? JSONSerialization.jsonObject(with: data),
              let doc = obj as? [String: Any] else {
            throw SettingsFailure(message: "settings.json is not valid JSON: refusing to modify")
        }
        return doc
    }

    func currentEnv() -> [String: String] {
        guard let doc = try? readDoc(), let env = doc["env"] as? [String: Any] else { return [:] }
        var out: [String: String] = [:]
        for (k, v) in env { if let s = v as? String { out[k] = s } }
        return out
    }

    func currentHasManagedApiKeyHelper() -> Bool {
        guard let doc = try? readDoc() else { return false }
        return isManagedApiKeyHelper(doc["apiKeyHelper"])
    }

    func currentHasManagedMcpServer() -> Bool {
        guard let doc = jsonRead(Paths.claudeJson) as? [String: Any],
              let servers = doc["mcpServers"] as? [String: Any] else { return false }
        return isManagedMcpServerEntry(servers[MCP_SERVER_NAME])
    }

    // MARK: backups

    func listBackups() -> [String] {
        guard let files = try? FileManager.default.contentsOfDirectory(atPath: Paths.backups) else { return [] }
        return files.filter { $0.hasSuffix(".json") }.sorted(by: >)
    }

    @discardableResult
    private func backupCurrent(tag: String) -> String? {
        guard let data = FileManager.default.contents(atPath: path) else { return nil }
        ensureDir(Paths.backups)
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd-HHmmss"
        let dest = Paths.backups + "/" + df.string(from: Date()) + "-" + tag + ".json"
        try? data.write(to: URL(fileURLWithPath: dest), options: .atomic)
        // keep newest 20
        let all = listBackups()
        for old in all.dropFirst(20) {
            try? FileManager.default.removeItem(atPath: Paths.backups + "/" + old)
        }
        return dest
    }

    // MARK: write

    /// Apply env changes: set dict entries and remove a key set.
    /// Returns backup path (if any). Throws on any failure; original file untouched in that case.
    @discardableResult
    func apply(set: [String: String], remove: [String],
               setApiKeyHelper: String? = nil,
               clearManagedApiKeyHelper: Bool = false,
               tag: String, maxRetries: Int = 3) throws -> String? {
        try withLock {
            for attempt in 0..<maxRetries {
                let doc = try readDoc()
                let beforeMTime = fileMTime(path)

                var env = (doc["env"] as? [String: Any]) ?? [:]
                for k in remove { env.removeValue(forKey: k) }
                for (k, v) in set { env[k] = v }

                var newDoc = doc
                if env.isEmpty {
                    newDoc.removeValue(forKey: "env")
                } else {
                    newDoc["env"] = env
                }
                // The user's own apiKeyHelper is kept in Store while console owns the key, and
                // put back when console is left. `savedHelper` is what Store holds after this write.
                let priorSaved = Store.savedApiKeyHelper()
                var savedHelper = priorSaved
                var restoredHelper: String? = nil
                let currentHelper = newDoc["apiKeyHelper"]
                if let h = setApiKeyHelper {
                    // Console chosen again (current is managed): keep what is saved.
                    // Otherwise the current value is the user's latest, string or absent.
                    if !isManagedApiKeyHelper(currentHelper) {
                        savedHelper = currentHelper as? String
                    }
                    newDoc["apiKeyHelper"] = h
                } else if clearManagedApiKeyHelper {
                    if isManagedApiKeyHelper(currentHelper) {
                        if let saved = savedHelper {
                            newDoc["apiKeyHelper"] = saved
                            restoredHelper = saved
                        } else {
                            newDoc.removeValue(forKey: "apiKeyHelper")
                        }
                    }
                    savedHelper = nil
                }

                // Re-check: Claude Code may have written the file between read and write.
                if let before = beforeMTime, let now = fileMTime(path), now != before, attempt + 1 < maxRetries {
                    Thread.sleep(forTimeInterval: 0.3)
                    continue
                }

                let backup = backupCurrent(tag: tag)
                // Store the user's value before settings.json loses it (the clear case is stored after the verified write).
                if savedHelper != nil, savedHelper != priorSaved {
                    Store.setSavedApiKeyHelper(savedHelper)
                    if Store.savedApiKeyHelper() != savedHelper {
                        Store.setSavedApiKeyHelper(priorSaved)
                        throw SettingsFailure(message: "cannot save the existing apiKeyHelper (settings untouched)")
                    }
                }
                if !jsonWrite(path, newDoc) {
                    Store.setSavedApiKeyHelper(priorSaved)
                    throw SettingsFailure(message: "atomic write failed")
                }

                // Verify read-back.
                let rollback = {
                    if let b = backup { try? FileManager.default.removeItem(atPath: self.path)
                        try? FileManager.default.copyItem(atPath: b, toPath: self.path) }
                    Store.setSavedApiKeyHelper(priorSaved)
                }
                let check = try readDoc()
                let envCheck = (check["env"] as? [String: Any]) ?? [:]
                for (k, v) in set {
                    if envCheck[k] as? String != v {
                        rollback()
                        throw SettingsFailure(message: "verification failed after write (rolled back)")
                    }
                }
                for k in remove {
                    if envCheck[k] != nil {
                        rollback()
                        throw SettingsFailure(message: "verification failed after write (rolled back)")
                    }
                }
                if let h = setApiKeyHelper, check["apiKeyHelper"] as? String != h {
                    rollback()
                    throw SettingsFailure(message: "verification failed after write (rolled back)")
                }
                if clearManagedApiKeyHelper && isManagedApiKeyHelper(check["apiKeyHelper"]) {
                    rollback()
                    throw SettingsFailure(message: "verification failed after write (rolled back)")
                }
                if let r = restoredHelper, check["apiKeyHelper"] as? String != r {
                    rollback()
                    throw SettingsFailure(message: "verification failed after write (rolled back)")
                }
                if savedHelper != priorSaved { Store.setSavedApiKeyHelper(savedHelper) }
                return backup
            }
            throw SettingsFailure(message: "settings.json kept changing during write; aborted")
        }
    }

    /// Restore a specific backup file (backing up current state first).
    @discardableResult
    func restore(backupFile: String) throws -> String {
        try withLock {
            guard let data = FileManager.default.contents(atPath: backupFile),
                  (try? JSONSerialization.jsonObject(with: data)) is [String: Any] else {
                throw SettingsFailure(message: "backup is missing or not valid JSON")
            }
            guard let cur = backupCurrent(tag: "pre-restore") else {
                throw SettingsFailure(message: "cannot read current settings")
            }
            if !jsonWrite(path, try JSONSerialization.jsonObject(with: data)) {
                try? FileManager.default.copyItem(atPath: cur, toPath: path)
                throw SettingsFailure(message: "restore write failed")
            }
            return cur
        }
    }

    /// Add or remove only our managed `console-credit` entry in ~/.claude.json "mcpServers".
    /// Never touches user-defined MCP servers or other top-level keys.
    func setManagedMcpServer(enabled: Bool, command: String, extraEnv: [String: String] = [:]) throws {
        try withLock {
            let mcpPath = Paths.claudeJson
            let fm = FileManager.default
            var doc: [String: Any] = [:]
            var mode = 0o600
            let exists = fm.fileExists(atPath: mcpPath)

            if exists {
                if let attrs = try? fm.attributesOfItem(atPath: mcpPath),
                   let p = attrs[.posixPermissions] as? Int {
                    mode = p
                }
                guard let data = fm.contents(atPath: mcpPath) else {
                    throw SettingsFailure(message: "cannot read \(mcpPath)")
                }
                if String(data: data, encoding: .utf8)?
                    .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty != true {
                    guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                        throw SettingsFailure(message: ".claude.json is not valid JSON: refusing to modify")
                    }
                    doc = obj
                }
            } else if !enabled {
                return
            }

            var servers = (doc["mcpServers"] as? [String: Any]) ?? [:]
            if !enabled {
                guard isManagedMcpServerEntry(servers[MCP_SERVER_NAME]) else { return }
                servers.removeValue(forKey: MCP_SERVER_NAME)
            } else {
                servers[MCP_SERVER_NAME] = [
                    "type": "stdio",
                    "command": command,
                    "args": [MANAGED_MCP_ARG],
                    "env": extraEnv
                ] as [String: Any]
            }
            doc["mcpServers"] = servers

            var bakPath: String? = nil
            if exists, let raw = fm.contents(atPath: mcpPath) {
                let bakDir = Paths.backups + "/mcp"
                ensureDir(bakDir)
                let df = DateFormatter()
                df.dateFormat = "yyyy-MM-dd-HHmmss"
                let dest = bakDir + "/" + df.string(from: Date()) + (enabled ? "-hybrid.bak" : "-unhybrid.bak")
                try? raw.write(to: URL(fileURLWithPath: dest), options: .atomic)
                bakPath = dest
                if let all = try? fm.contentsOfDirectory(atPath: bakDir).sorted(by: >) {
                    for old in all.dropFirst(10) { try? fm.removeItem(atPath: bakDir + "/" + old) }
                }
            }

            if !jsonWrite(mcpPath, doc, fileMode: mode) {
                throw SettingsFailure(message: "atomic write to .claude.json failed")
            }
            if currentHasManagedMcpServer() != enabled {
                if let b = bakPath {
                    try? fm.removeItem(atPath: mcpPath)
                    try? fm.copyItem(atPath: b, toPath: mcpPath)
                }
                throw SettingsFailure(message: ".claude.json verification failed (rolled back)")
            }
        }
    }
}
