import Foundation

/// Arguments of the key helpers a session profile names in `apiKeyHelper`.
let MANAGED_KEY_HELPER_ARG = CLICommand.keychainKey.rawValue
/// `backend-key <kind> --for <base URL>`: the key of a backend, read from that backend's own
/// files, printed only for the base URL the backend is configured with now (`backendKey`).
let BACKEND_KEY_HELPER_ARG = CLICommand.backendKey.rawValue
let BACKEND_KEY_FOR_ARG = "--for"

/// True for an apiKeyHelper that claude-switch wrote (`apiKeyHelperLine`): a quoted
/// executable followed by `keychain-key`, by `backend-key <kind> --for <base URL>` (the URL one shell word), or by
/// `backend-key <kind>`, the form claude-switch wrote before card k30 (`backend-key` refuses it).
/// Any other value is the user's own.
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

/// Claude Code's two global files, `settings.json` and `.claude.json`, read and never written:
/// claude-switch has no function that writes either (docs/05).
/// An absent, empty or malformed file reads as an empty document.
enum GlobalSettings {
    static func readDoc() -> [String: Any] {
        jsonRead(Paths.settings) as? [String: Any] ?? [:]
    }

    static func currentEnv() -> [String: String] {
        (readDoc()["env"] as? [String: Any] ?? [:]).compactMapValues { $0 as? String }
    }

    static func currentHasManagedApiKeyHelper() -> Bool {
        isManagedApiKeyHelper(readDoc()["apiKeyHelper"])
    }

    static func currentHasManagedMcpServer() -> Bool {
        let doc = jsonRead(Paths.claudeJson) as? [String: Any]
        let servers = doc?["mcpServers"] as? [String: Any]
        return isManagedMcpServerEntry(servers?[MCP_SERVER_NAME])
    }

    static func leftovers() -> GlobalLeftovers {
        let env = currentEnv()
        return GlobalLeftovers(envKeys: MANAGED_KEYS.filter { env[$0]?.isEmpty == false },
                               hasManagedApiKeyHelper: currentHasManagedApiKeyHelper(),
                               hasManagedMcpServer: currentHasManagedMcpServer(),
                               hasSavedApiKeyHelper: Store.load().savedApiKeyHelper != nil)
    }
}

/// What a claude-switch before card k45 can have left in the global files. `status` and the menu
/// show the names and how to remove them, never a value; claude-switch removes nothing itself
/// (docs/05 5.6).
struct GlobalLeftovers {
    /// MANAGED_KEYS with a value in settings.json `env`. The user can have written the same keys,
    /// and the two cannot be told apart.
    var envKeys: [String] = []
    var hasManagedApiKeyHelper = false
    var hasManagedMcpServer = false
    /// config.json holds the user's own apiKeyHelper, which an older claude-switch replaced.
    var hasSavedApiKeyHelper = false

    /// `run official` starts `claude` without options, so these still decide where it sends requests.
    var changesBackend: Bool { !envKeys.isEmpty || hasManagedApiKeyHelper }

    /// The items by their place in the files, e.g. `settings.json env.ANTHROPIC_BASE_URL`.
    var names: [String] {
        envKeys.map { "settings.json env.\($0)" }
            + (hasManagedApiKeyHelper ? ["settings.json apiKeyHelper"] : [])
            + (hasManagedMcpServer ? [".claude.json mcpServers.\(MCP_SERVER_NAME)"] : [])
    }

    /// How the user removes them, one line per step. The saved apiKeyHelper is named only while
    /// the managed one is still in settings.json: otherwise there is nothing to put back.
    var removalSteps: [String] {
        var steps: [String] = []
        if hasManagedMcpServer { steps.append("claude mcp remove \(MCP_SERVER_NAME) -s user") }
        if changesBackend { steps.append(T("leftover.edit") + " " + Paths.settings) }
        if !envKeys.isEmpty { steps.append(T("leftover.env")) }
        if hasManagedApiKeyHelper && hasSavedApiKeyHelper {
            steps.append(T("leftover.helper") + " " + Paths.configFile)
        }
        steps.append(T("leftover.old"))
        return steps
    }
}
