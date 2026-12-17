import Foundation

let MCP_SERVER_NAME = "console-credit"
let MANAGED_MCP_ARG = CLICommand.mcpServer.rawValue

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
            "description": "Delegate token-heavy code review, refactoring drafts, test generation, or multi-file analysis to Anthropic Console API credits so the main OAuth session preserves its quota. This server reads no files: put the text to analyze in 'prompt', for example what you read with the Read tool, so Claude Code's permission rules decide which files can be sent.",
            "inputSchema": [
                "type": "object",
                "properties": [
                    "prompt": [
                        "type": "string",
                        "description": "Task instructions, review checklist, or generation request, followed by the text to analyze. The whole text is sent to the Console API as given."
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
                "required": ["prompt"],
                "additionalProperties": false
            ]
        ],
        [
            "name": "console_models",
            "description": "List available Anthropic Console API models and the active default model for console_analyze.",
            "inputSchema": [
                "type": "object",
                "properties": [String: Any](),
                "additionalProperties": false
            ]
        ]
    ]
}

/// The argument keys of `args` that the tool `name` does not declare in its `inputSchema.properties`,
/// sorted, with the declared keys sorted; nil when the tool is unknown or every key is declared.
private func undeclaredArguments(tool name: String, args: [String: Any]) -> (undeclared: [String], declared: [String])? {
    guard let tool = mcpToolDefinitions().first(where: { ($0["name"] as? String) == name }),
          let properties = (tool["inputSchema"] as? [String: Any])?["properties"] as? [String: Any] else { return nil }
    let undeclared = args.keys.filter { properties[$0] == nil }.sorted()
    guard !undeclared.isEmpty else { return nil }
    return (undeclared, properties.keys.sorted())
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

private func handleConsoleAnalyze(_ args: [String: Any]) -> (text: String, isError: Bool) {
    guard let key = readKeychainKey(.console), !key.isEmpty else {
        return (T("note.console.nokey"), true)
    }
    guard let prompt = args["prompt"] as? String,
          !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        return ("missing required 'prompt' string", true)
    }

    let cfg = Store.load()
    let b = discoverConsole(cfg: cfg)
    let chosenModel = pickHybridModel(explicit: args["model"] as? String, cfg: cfg, backend: b)
    let maxTok = min(max((args["max_tokens"] as? Int) ?? 8192, 64), 32768)

    let base = Paths.consoleBase.hasSuffix("/") ? String(Paths.consoleBase.dropLast()) : Paths.consoleBase
    let url = base + "/v1/messages"
    var bodyObj: [String: Any] = [
        "model": chosenModel,
        "max_tokens": maxTok,
        "messages": [["role": "user", "content": prompt]]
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
                                "out_tokens": outTok])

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
            // An argument the tool does not declare would be dropped without a word, and the caller
            // would believe it took effect (`files` was removed; a typo such as `promt` is the same).
            if let bad = undeclaredArguments(tool: name, args: args) {
                mcpError(id: reqId, code: -32602, message: "\(name) does not declare argument \(bad.undeclared.joined(separator: ", ")); declared: \(bad.declared.isEmpty ? "none" : bad.declared.joined(separator: ", "))")
                continue
            }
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
