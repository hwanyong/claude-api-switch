import Foundation

let MCP_SERVER_NAME = "console-credit"
let MANAGED_MCP_ARG = "mcp-server"
private let MAX_MCP_FILE_BYTES = 1_500_000

private func mcpWrite(_ obj: [String: Any]) {
    guard let data = try? JSONSerialization.data(withJSONObject: obj, options: [.withoutEscapingSlashes]) else { return }
    FileHandle.standardOutput.write(data)
    FileHandle.standardOutput.write(Data("\n".utf8))
    fflush(stdout)
}

private func mcpResult(id: Any, result: [String: Any]) {
    mcpWrite(["jsonrpc": "2.0", "id": id, "result": result])
}

private func mcpError(id: Any, code: Int, message: String) {
    mcpWrite(["jsonrpc": "2.0", "id": id, "error": ["code": code, "message": message]])
}

private func mcpToolDefinitions() -> [[String: Any]] {
    return [
        [
            "name": "console_analyze",
            "description": "Delegate token-heavy code review, refactoring drafts, test generation, or multi-file analysis to Anthropic Console API credits so the main OAuth session preserves its quota and context window. Pass local paths in 'files' so this server reads them directly from disk.",
            "inputSchema": [
                "type": "object",
                "properties": [
                    "prompt": [
                        "type": "string",
                        "description": "Task instructions, review checklist, or generation request."
                    ],
                    "files": [
                        "type": "array",
                        "items": ["type": "string"],
                        "description": "Optional file paths read directly from disk and attached as context. Only files under the workspace (the server's working directory) are read. The call fails and nothing is sent when a path leads outside it (also through a symlink), when the workspace is the home folder or above it, or when a file is a known secret (~/.ssh, ~/.aws, .env, *.pem, id_* and the like)."
                    ],
                    "system": [
                        "type": "string",
                        "description": "Optional system prompt override."
                    ],
                    "model": [
                        "type": "string",
                        "description": "Optional Console model id override (leave omitted to use configured default)."
                    ],
                    "max_tokens": [
                        "type": "integer",
                        "description": "Maximum output tokens (default 8192, max 32768)."
                    ]
                ],
                "required": ["prompt"]
            ]
        ],
        [
            "name": "console_models",
            "description": "List available Anthropic Console API models and the active default model for console_analyze.",
            "inputSchema": [
                "type": "object",
                "properties": [String: Any]()
            ]
        ]
    ]
}

private func pickHybridModel(explicit: String?, cfg: StoreConfig, backend: Backend) -> String {
    if let m = explicit?.trimmingCharacters(in: .whitespacesAndNewlines), !m.isEmpty, m != "auto", m != "default" {
        return m
    }
    if let m = cfg.modelFor?["hybrid"], !m.isEmpty { return m }
    if let m = cfg.modelFor?["console"], !m.isEmpty { return m }
    if let hit = backend.models.first(where: { $0.id.contains("sonnet") }) { return hit.id }
    if let hit = backend.models.first(where: { $0.id.contains("fable") }) { return hit.id }
    return backend.models.first?.id ?? "claude-sonnet-4-6"
}

// MARK: - console_analyze file scope
//
// The workspace is the server's working directory. A file is read only when the workspace is below
// the home folder or apart from it, the file lies under the workspace after realpath(3), and it is
// not a known secret. Folders are compared by device and inode, so another spelling of the same
// folder (letter case, firmlink) does not pass. SECURITY.md "console_analyze file scope" lists the
// same rules.

/// Folders under the home folder whose contents are credentials.
private let SECRET_HOME_DIRS = [".ssh", ".aws", ".gnupg", ".azure", ".kube", ".config/gh",
                                ".config/gcloud", "Library/Keychains"]
/// File names that hold credentials wherever they are, in lower case.
private let SECRET_NAMES: Set<String> = [".env", ".envrc", ".netrc", ".npmrc", ".pypirc", ".git-credentials",
                                         ".htpasswd", ".credentials.json", "credentials", "credentials.json",
                                         "credentials.toml", "secrets.json", "secrets.toml", "secrets.yaml",
                                         "secrets.yml"]
private let SECRET_SUFFIXES = [".pem", ".key", ".p8", ".p12", ".pfx", ".ppk", ".jks", ".keystore",
                               ".keychain", ".keychain-db"]
/// `.env.<x>` files that by convention hold no values.
private let ENV_TEMPLATES: Set<String> = [".env.example", ".env.sample", ".env.template"]

private struct FileID: Equatable {
    let device: dev_t
    let inode: ino_t
}

/// Identity of the file or folder `path` leads to; nil when there is none.
private func fileID(_ path: String) -> FileID? {
    var info = stat()
    guard stat(path, &info) == 0 else { return nil }
    return FileID(device: info.st_dev, inode: info.st_ino)
}

/// realpath(3): every symlink and `..` resolved; nil when the path does not exist.
private func canonicalPath(_ path: String) -> String? {
    guard let resolved = realpath(path, nil) else { return nil }
    defer { free(resolved) }
    return String(cString: resolved)
}

/// The absolute `path` followed by each folder above it, up to `/`.
private func selfAndAncestors(_ path: String) -> [String] {
    var chain = [path]
    var current = path as NSString
    while current.isAbsolutePath && current.length > 1 {
        current = current.deletingLastPathComponent as NSString
        chain.append(current as String)
    }
    return chain
}

private func isSecretName(_ name: String) -> Bool {
    let n = name.lowercased()
    if n.hasPrefix(".env.") { return !ENV_TEMPLATES.contains(n) }
    return n.hasPrefix("id_") || SECRET_NAMES.contains(n) || SECRET_SUFFIXES.contains { n.hasSuffix($0) }
}

/// Why no file may be read from `workspace`; nil when it can be a scope.
private func workspaceRefusal(_ workspace: String) -> String? {
    guard let root = fileID(workspace) else { return "the workspace cannot be checked" }
    let home = canonicalPath(Paths.home) ?? Paths.home
    // The data volume leads to the same home folder by a second path (firmlink).
    let homeAndAbove = selfAndAncestors(home) + selfAndAncestors("/System/Volumes/Data" + home)
    guard homeAndAbove.contains(where: { fileID($0) == root }) else { return nil }
    return "the workspace \(workspace) is the home folder or above it; start the session in a project folder"
}

/// Why the file opened at the canonical `path`, asked for as `asked`, must not be read; nil when it
/// may. `info` is fstat(2) of the open descriptor, so it describes the file that would be read.
private func fileRefusal(asked: String, path: String, info: stat, workspace: String) -> String? {
    let folders = selfAndAncestors(path).dropFirst().compactMap { fileID($0) }
    guard let root = fileID(workspace), folders.contains(root) else {
        return "resolves to \(path), outside the workspace \(workspace)"
    }
    // The app's own folder and the files below also hold keys (SECURITY.md "What the binary touches").
    let secretDirs = SECRET_HOME_DIRS.map { Paths.home + "/" + $0 } + [Paths.appSupport, Paths.strataInstances]
    if let dir = secretDirs.first(where: { fileID($0).map(folders.contains) == true }) {
        return "resolves to \(path), inside the credential folder \(dir)"
    }
    let secretFiles = [Paths.claudeJson, Paths.settings, Paths.codexHome + "/auth.json", Paths.omlxSettings,
                       Paths.home + "/.docker/config.json"]
    let id = FileID(device: info.st_dev, inode: info.st_ino)
    if secretFiles.contains(where: { fileID($0) == id }) {
        return "resolves to \(path), a settings file that can hold a key"
    }
    // A second hard link can name a credential file from inside the workspace.
    if info.st_mode & S_IFMT == S_IFREG && info.st_nlink > 1 {
        return "resolves to \(path), a file with more than one hard link"
    }
    if [asked, path].contains(where: { isSecretName(($0 as NSString).lastPathComponent) }) {
        return "resolves to \(path), a file name used for secrets"
    }
    return nil
}

private func handleConsoleAnalyze(_ args: [String: Any]) -> (text: String, isError: Bool) {
    guard let key = readConsoleKey(), !key.isEmpty else {
        return (T("note.console.nokey"), true)
    }
    guard let prompt = args["prompt"] as? String,
          !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        return ("missing required 'prompt' string", true)
    }

    // Every file is opened, checked and read before any request: one refusal ends the call.
    let rawFiles = (args["files"] as? [String]) ?? []
    let cwd = FileManager.default.currentDirectoryPath
    let workspace = canonicalPath(cwd) ?? cwd
    let scopeRefusal = rawFiles.isEmpty ? nil : workspaceRefusal(workspace)
    var sections: [String] = []
    var refusals: [String] = []
    var totalBytes = 0
    for rawPath in rawFiles {
        if let reason = scopeRefusal {
            refusals.append("refused \"\(rawPath)\": \(reason)")
            continue
        }
        let full = rawPath.hasPrefix("/") ? rawPath : (workspace as NSString).appendingPathComponent(rawPath)
        // O_NOFOLLOW_ANY: a symlink put into the resolved path afterwards makes open(2) fail.
        let path = canonicalPath(full)
        let fd = path.map { open($0, O_RDONLY | O_NONBLOCK | O_NOFOLLOW_ANY) } ?? -1
        defer { if fd >= 0 { close(fd) } }
        var info = stat()
        guard let path, fd >= 0, fstat(fd, &info) == 0 else {
            sections.append("<file path=\"\(rawPath)\" error=\"unreadable_or_missing\" />")
            continue
        }
        if let reason = fileRefusal(asked: rawPath, path: path, info: info, workspace: workspace) {
            refusals.append("refused \"\(rawPath)\": \(reason)")
            continue
        }
        guard info.st_mode & S_IFMT == S_IFREG, 
              let d = try? FileHandle(fileDescriptor: fd, closeOnDealloc: false).readToEnd() ?? Data() else {
            sections.append("<file path=\"\(rawPath)\" error=\"unreadable_or_missing\" />")
            continue
        }
        if totalBytes + d.count > MAX_MCP_FILE_BYTES {
            sections.append("<file path=\"\(rawPath)\" skipped=\"exceeded_1.5MB_attachment_budget\" />")
            continue
        }
        guard let text = String(data: d, encoding: .utf8) else {
            sections.append("<file path=\"\(rawPath)\" skipped=\"binary_or_non_utf8\" />")
            continue
        }
        totalBytes += d.count
        sections.append("<file path=\"\(rawPath)\">\n\(text)\n</file>")
    }
    guard refusals.isEmpty else {
        return ((["console_analyze sent nothing."] + refusals).joined(separator: "\n"), true)
    }

    let cfg = Store.load()
    let b = discoverConsole(cfg: cfg)
    let chosenModel = pickHybridModel(explicit: args["model"] as? String, cfg: cfg, backend: b)
    let maxTok = min(max((args["max_tokens"] as? Int) ?? 8192, 64), 32768)

    sections.append(prompt)
    let fullPrompt = sections.joined(separator: "\n\n")

    let base = Paths.consoleBase.hasSuffix("/") ? String(Paths.consoleBase.dropLast()) : Paths.consoleBase
    let url = base + "/v1/messages"
    var bodyObj: [String: Any] = [
        "model": chosenModel,
        "max_tokens": maxTok,
        "messages": [["role": "user", "content": fullPrompt]]
    ]
    if let sys = args["system"] as? String, !sys.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        bodyObj["system"] = sys
    }
    guard let bodyData = try? JSONSerialization.data(withJSONObject: bodyObj) else {
        return ("failed to encode request JSON", true)
    }

    let r = httpRequest(url, method: "POST", headers: [
        "content-type": "application/json",
        "anthropic-version": "2023-06-01",
        "x-api-key": key
    ], body: bodyData, timeout: 180)

    guard r.status == 200,
          let respObj = try? JSONSerialization.jsonObject(with: r.data) as? [String: Any] else {
        let snippet = String(data: r.data.prefix(500), encoding: .utf8) ?? ""
        logEvent("mcp.analyze.fail", ["model": chosenModel, "status": r.status, "error": r.error ?? snippet])
        return ("Console API error (HTTP \(r.status)): \(r.error ?? snippet)", true)
    }

    let blocks = (respObj["content"] as? [[String: Any]]) ?? []
    let outText = blocks.compactMap { blk -> String? in
        guard (blk["type"] as? String) == "text" else { return nil }
        return blk["text"] as? String
    }.joined(separator: "\n")

    let usage = respObj["usage"] as? [String: Any]
    let inTok = (usage?["input_tokens"] as? Int) ?? 0
    let outTok = (usage?["output_tokens"] as? Int) ?? 0
    let actualModel = (respObj["model"] as? String) ?? chosenModel
    logEvent("mcp.analyze.ok", ["model": actualModel, "in_tokens": inTok,
                                "out_tokens": outTok, "files": rawFiles.count])

    let footer = "\n\n---\n[\(MCP_SERVER_NAME) · model=\(actualModel) · in=\(inTok) out=\(outTok) tokens]"
    return (outText + footer, false)
}

private func handleConsoleModels() -> (text: String, isError: Bool) {
    let cfg = Store.load()
    let b = discoverConsole(cfg: cfg)
    guard b.present else { return (T("note.console.nokey"), true) }
    guard b.serving else { return (T("note.console.down"), true) }
    let defModel = pickHybridModel(explicit: nil, cfg: cfg, backend: b)
    var lines = ["default_model: \(defModel)", "available_models (\(b.models.count)):"]
    for m in b.models {
        let ctx = m.ctx.map { " (\($0) ctx)" } ?? ""
        lines.append("- \(m.id)\(ctx)")
    }
    return (lines.joined(separator: "\n"), false)
}

/// Newline-delimited JSON-RPC 2.0 MCP server over stdio.
func mcpServerMain() -> Int32 {
    while let line = readLine(strippingNewline: true) {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { continue }
        guard let data = trimmed.data(using: .utf8),
              let req = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            continue
        }
        let method = (req["method"] as? String) ?? ""
        let hasId = req.keys.contains("id")
        let reqId: Any = req["id"] ?? NSNull()

        switch method {
        case "initialize":
            let params = req["params"] as? [String: Any]
            let proto = (params?["protocolVersion"] as? String) ?? "2024-11-05"
            if hasId {
                mcpResult(id: reqId, result: [
                    "protocolVersion": proto,
                    "capabilities": ["tools": [String: Any]()],
                    "serverInfo": ["name": MCP_SERVER_NAME, "version": "0.2.0"]
                ])
            }
        case "ping":
            if hasId { mcpResult(id: reqId, result: [String: Any]()) }
        case "tools/list":
            if hasId { mcpResult(id: reqId, result: ["tools": mcpToolDefinitions()]) }
        case "tools/call":
            guard hasId else { continue }
            let params = (req["params"] as? [String: Any]) ?? [:]
            let name = (params["name"] as? String) ?? ""
            let args = (params["arguments"] as? [String: Any]) ?? [:]
            let res: (text: String, isError: Bool)
            switch name {
            case "console_analyze": res = handleConsoleAnalyze(args)
            case "console_models":  res = handleConsoleModels()
            default:                res = ("unknown tool: \(name)", true)
            }
            mcpResult(id: reqId, result: [
                "content": [["type": "text", "text": res.text]],
                "isError": res.isError
            ])
        default:
            if hasId {
                mcpError(id: reqId, code: -32601, message: "Method not found: \(method)")
            }
        }
    }
    return 0
}
