import Foundation
import Darwin

// MARK: - Claude Code session discovery & multi-session resolution

struct SessionRecord {
    var id: String
    var projectDirName: String
    var cwd: String?
    var branch: String?
    var lastPrompt: String?
    var updatedAt: Date

    var shortId: String { String(id.prefix(8)) }
}

enum SessionResolveResult {
    case resolved(SessionRecord)
    case passthrough(String)
    case ambiguous([SessionRecord])
    case notFound
}

/// Encodes a workspace path the same way Claude Code names ~/.claude/projects/<dir>:
/// every non-alphanumeric ASCII scalar becomes "-".
func encodeClaudeProjectDir(_ rawPath: String) -> String {
    let std = URL(fileURLWithPath: rawPath).standardizedFileURL.path
    var out = ""
    out.reserveCapacity(std.count)
    for u in std.unicodeScalars {
        let v = u.value
        let isAlphaNum = (v >= 48 && v <= 57) || (v >= 65 && v <= 90) || (v >= 97 && v <= 122)
        out.append(isAlphaNum ? Character(u) : "-")
    }
    return out
}

private func cleanSnippet(_ raw: String, maxChars: Int = 56) -> String? {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty { return nil }
    if trimmed.hasPrefix("<local-command") || trimmed.hasPrefix("<command-name>") { return nil }
    let single = trimmed
        .replacingOccurrences(of: "\r", with: " ")
        .replacingOccurrences(of: "\n", with: " ")
        .split(whereSeparator: { $0.isWhitespace })
        .joined(separator: " ")
    guard !single.isEmpty else { return nil }
    if single.count <= maxChars { return single }
    return String(single.prefix(maxChars - 1)) + "…"
}

private func extractUserText(_ msg: Any?) -> String? {
    if let s = msg as? String { return cleanSnippet(s) }
    guard let dict = msg as? [String: Any] else { return nil }
    if let s = dict["content"] as? String { return cleanSnippet(s) }
    if let arr = dict["content"] as? [[String: Any]] {
        for part in arr where (part["type"] as? String) == "text" {
            if let t = part["text"] as? String, let c = cleanSnippet(t) { return c }
        }
    }
    return nil
}

private func headText(_ path: String, maxBytes: Int = 8192) -> String? {
    guard let fh = FileHandle(forReadingAtPath: path) else { return nil }
    defer { try? fh.close() }
    guard let data = try? fh.read(upToCount: maxBytes) else { return nil }
    return String(decoding: data, as: UTF8.self)
}

private func parseSessionFile(_ path: String, id: String, projName: String, mtime: Date) -> SessionRecord {
    var rec = SessionRecord(id: id, projectDirName: projName, cwd: nil, branch: nil, lastPrompt: nil, updatedAt: mtime)

    if let head = headText(path, maxBytes: 8192) {
        for line in head.split(separator: "\n") {
            guard line.first == "{",
                  let obj = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else { continue }
            if rec.cwd == nil, let c = obj["cwd"] as? String, !c.isEmpty { rec.cwd = c }
            if rec.branch == nil, let b = obj["gitBranch"] as? String, !b.isEmpty { rec.branch = b }
            if rec.cwd != nil && rec.branch != nil { break }
        }
    }

    if let tail = tailText(path, maxBytes: 32_768) {
        for line in tail.split(separator: "\n").reversed() {
            guard line.first == "{",
                  let obj = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else { continue }
            if rec.cwd == nil, let c = obj["cwd"] as? String, !c.isEmpty { rec.cwd = c }
            if rec.branch == nil, let b = obj["gitBranch"] as? String, !b.isEmpty { rec.branch = b }
            if rec.lastPrompt == nil {
                let typ = (obj["type"] as? String) ?? ""
                if typ == "last-prompt", let lp = obj["lastPrompt"] as? String, let c = cleanSnippet(lp) {
                    rec.lastPrompt = c
                } else if typ == "user", let c = extractUserText(obj["message"]) {
                    rec.lastPrompt = c
                }
            }
            if rec.cwd != nil && rec.lastPrompt != nil { break }
        }
    }
    return rec
}

func listProjectSessions(cwd: String = FileManager.default.currentDirectoryPath,
                         allProjects: Bool = false,
                         includeWorktrees: Bool = true,
                         limit: Int = 20) -> [SessionRecord] {
    let fm = FileManager.default
    let projectsRoot = Paths.claudeDir + "/projects"
    guard let allDirs = try? fm.contentsOfDirectory(atPath: projectsRoot) else { return [] }

    let encStd = encodeClaudeProjectDir(cwd)
    let resolvedCwd = URL(fileURLWithPath: cwd).resolvingSymlinksInPath().path
    let encReal = encodeClaudeProjectDir(resolvedCwd)

    let targetDirs: [String]
    if allProjects {
        targetDirs = allDirs
    } else {
        targetDirs = allDirs.filter { d in
            if d == encStd || d == encReal { return true }
            if includeWorktrees && (d.hasPrefix(encStd + "--") || d.hasPrefix(encReal + "--")) { return true }
            return false
        }
    }

    var candidates: [(path: String, id: String, proj: String, mtime: Date)] = []
    for d in targetDirs {
        let dirPath = projectsRoot + "/" + d
        guard let files = try? fm.contentsOfDirectory(atPath: dirPath) else { continue }
        for f in files where f.hasSuffix(".jsonl") {
            let id = String(f.dropLast(6))
            let full = dirPath + "/" + f
            guard let mt = fileMTime(full) else { continue }
            candidates.append((full, id, d, mt))
        }
    }
    candidates.sort { $0.mtime > $1.mtime }
    return candidates.prefix(max(1, limit)).map { parseSessionFile($0.path, id: $0.id, projName: $0.proj, mtime: $0.mtime) }
}

func resolveSessionId(_ rawQuery: String, cwd: String = FileManager.default.currentDirectoryPath) -> SessionResolveResult {
    let q = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard !q.isEmpty else { return .notFound }

    let local = listProjectSessions(cwd: cwd, allProjects: false, includeWorktrees: true, limit: 200)
    if let exact = local.first(where: { $0.id.lowercased() == q }) {
        return .resolved(exact)
    }
    let localPref = local.filter { $0.id.lowercased().hasPrefix(q) }
    if localPref.count == 1 { return .resolved(localPref[0]) }
    if localPref.count > 1 { return .ambiguous(Array(localPref.prefix(8))) }

    let global = listProjectSessions(cwd: cwd, allProjects: true, includeWorktrees: true, limit: 500)
    if let exact = global.first(where: { $0.id.lowercased() == q }) {
        return .resolved(exact)
    }
    let globalPref = global.filter { $0.id.lowercased().hasPrefix(q) }
    if globalPref.count == 1 { return .resolved(globalPref[0]) }
    if globalPref.count > 1 { return .ambiguous(Array(globalPref.prefix(8))) }

    // Full UUID not yet indexed on disk: allow passthrough to claude --resume.
    let uuidPattern = #"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$"#
    if q.range(of: uuidPattern, options: .regularExpression) != nil {
        return .passthrough(q)
    }
    return .notFound
}

func formatRelativeAge(_ date: Date) -> String {
    let sec = max(0, Int(Date().timeIntervalSince(date)))
    if sec < 60 { return "\(sec)s" }
    if sec < 3600 { return "\(sec / 60)m" }
    if sec < 86400 { return "\(sec / 3600)h" }
    return "\(sec / 86400)d"
}

func printSessionTable(_ rows: [SessionRecord], showProject: Bool) {
    if rows.isEmpty {
        print(T("ask.nosessions"))
        return
    }
    for r in rows {
        let age = formatRelativeAge(r.updatedAt).padding(toLength: 4, withPad: " ", startingAt: 0)
        let br = (r.branch ?? "-").padding(toLength: 10, withPad: " ", startingAt: 0)
        let proj = showProject
            ? ("[" + ((r.cwd as NSString?)?.lastPathComponent ?? r.projectDirName) + "] ")
            : ""
        let prompt = r.lastPrompt.map { "\"\($0)\"" } ?? "(no prompt)"
        print("  \(r.shortId)  (\(r.id))  \(age)  \(br)  \(proj)\(prompt)")
    }
}

// MARK: - Fast zero-network Console profile & claude binary lookup

func ensureFastConsoleProfile(modelOverride: String?) -> (ok: Bool, pathOrError: String) {
    guard let key = readConsoleKey(), !key.isEmpty else {
        return (false, T("note.console.nokey"))
    }
    let cfg = Store.load()
    let rawModel = modelOverride ?? cfg.modelFor?["console"]
    let sel = (rawModel == "auto" || rawModel == "default" || rawModel?.isEmpty == true) ? nil : rawModel

    // ANTHROPIC_BASE_URL is "" without an override (sessionProfileEnv), so a global base
    // in ~/.claude/settings.json does not carry over and Claude Code uses its default.
    var env: [String: String] = [ENV_ATTR: "0"]
    if let cb = Paths.consoleBaseOverride, !cb.isEmpty {
        env[ENV_BASE] = cb.hasSuffix("/") ? String(cb.dropLast()) : cb
    }
    if let m = sel { env[ENV_MODEL] = m }

    var doc: [String: Any] = [
        "apiKeyHelper": apiKeyHelperLine(consoleKeyHelper()),
        "env": sessionProfileEnv(env)
    ]
    let ov = cfg.policyFor?["console"] ?? BackendPolicy()
    if ov.statusLine ?? true {
        doc["statusLine"] = ["type": "command", "command": "\"\(selfExe())\" statusline || true"]
    }
    ensureDir(Paths.profiles)
    let path = Paths.profiles + "/console-ask.json"
    guard jsonWrite(path, doc, fileMode: 0o600) else {
        return (false, "failed to write \(path)")
    }
    return (true, path)
}

func findClaudeExecutable() -> String? {
    let fm = FileManager.default
    if let envBin = ProcessInfo.processInfo.environment["CLAUDE_BIN"], !envBin.isEmpty,
       fm.isExecutableFile(atPath: envBin) {
        return envBin
    }
    let candidates = [
        "/opt/homebrew/bin/claude",
        Paths.home + "/.local/bin/claude",
        "/usr/local/bin/claude",
        Paths.home + "/.claude/local/claude"
    ]
    for c in candidates where fm.isExecutableFile(atPath: c) { return c }
    let which = runProcess("/usr/bin/which", ["claude"], timeout: 3)
    let p = which.out.trimmingCharacters(in: .whitespacesAndNewlines)
    if which.code == 0 && !p.isEmpty && fm.isExecutableFile(atPath: p) { return p }
    return nil
}

// MARK: - CLI commands: `sessions`, `ask`, `install-cli`

func sessionsMain(_ args: [String]) -> Int32 {
    let all = args.contains("-a") || args.contains("--all")
    var limit = 15
    if let i = args.firstIndex(of: "--limit"), i + 1 < args.count, let n = Int(args[i + 1]) {
        limit = max(1, n)
    }
    let rows = listProjectSessions(allProjects: all, includeWorktrees: true, limit: limit)
    if args.contains("--json") {
        let iso = ISO8601DateFormatter()
        let arr: [[String: Any]] = rows.map {
            [
                "id": $0.id,
                "short_id": $0.shortId,
                "cwd": $0.cwd ?? "",
                "branch": $0.branch ?? "",
                "last_prompt": $0.lastPrompt ?? "",
                "updated_at": iso.string(from: $0.updatedAt)
            ]
        }
        if let d = try? JSONSerialization.data(withJSONObject: arr, options: [.prettyPrinted, .withoutEscapingSlashes]) {
            print(String(data: d, encoding: .utf8) ?? "[]")
        }
        return 0
    }
    printSessionTable(rows, showProject: all)
    return 0
}

private func printAskUsage(includeRecent: Bool) {
    print(T("ask.usage"))
    if includeRecent {
        let recent = listProjectSessions(allProjects: false, includeWorktrees: true, limit: 5)
        if !recent.isEmpty {
            print("\n" + T("ask.recent"))
            printSessionTable(recent, showProject: true)
        }
    }
}

func askMain(_ args: [String]) -> Int32 {
    var sessionQuery: String? = nil
    var useContinue = false
    var forceFork = false
    var forcePersist = false
    var listOnly = false
    var listAll = false
    var modelOverride: String? = nil
    var skipPerms = false
    var outputJson = false
    var promptParts: [String] = []

    var i = 0
    var afterDoubleDash = false
    while i < args.count {
        let a = args[i]
        if afterDoubleDash {
            promptParts.append(a)
            i += 1
            continue
        }
        switch a {
        case "--":
            afterDoubleDash = true
        case "-h", "--help":
            printAskUsage(includeRecent: true)
            return 0
        case "-l", "--list":
            listOnly = true
        case "-a", "--all":
            listAll = true
        case "-s", "--session", "-r", "--resume":
            guard i + 1 < args.count else {
                FileHandle.standardError.write(Data("error: \(a) requires a session ID or prefix\n".utf8))
                return 2
            }
            sessionQuery = args[i + 1]
            i += 1
        case "-c", "--continue":
            useContinue = true
        case "-f", "--fork":
            forceFork = true
        case "--persist":
            forcePersist = true
        case "-m", "--model":
            guard i + 1 < args.count else {
                FileHandle.standardError.write(Data("error: \(a) requires a model id\n".utf8))
                return 2
            }
            modelOverride = args[i + 1]
            i += 1
        case "-y", "--yolo", "--dangerously-skip-permissions":
            skipPerms = true
        case "--json":
            outputJson = true
        default:
            if a.hasPrefix("-s=") || a.hasPrefix("--session=") {
                sessionQuery = String(a.split(separator: "=", maxSplits: 1)[1])
            } else if a.hasPrefix("-m=") || a.hasPrefix("--model=") {
                modelOverride = String(a.split(separator: "=", maxSplits: 1)[1])
            } else {
                promptParts.append(a)
            }
        }
        i += 1
    }

    if listOnly {
        return sessionsMain(listAll ? ["--all"] : [])
    }

    if sessionQuery != nil && useContinue {
        FileHandle.standardError.write(Data("error: cannot combine --session (-s) and --continue (-c)\n".utf8))
        return 2
    }

    let prompt = promptParts.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    let stdinPiped = (isatty(STDIN_FILENO) == 0)
    if prompt.isEmpty && !stdinPiped {
        printAskUsage(includeRecent: true)
        return 2
    }

    let prof = ensureFastConsoleProfile(modelOverride: modelOverride)
    guard prof.ok else {
        FileHandle.standardError.write(Data("error: \(prof.pathOrError)\n".utf8))
        return 1
    }

    guard let claudeBin = findClaudeExecutable() else {
        FileHandle.standardError.write(Data("error: 'claude' CLI not found in PATH\n".utf8))
        return 1
    }

    let cwd = FileManager.default.currentDirectoryPath
    var targetCwd: String? = nil
    var resolvedSessionId: String? = nil

    if let sq = sessionQuery {
        switch resolveSessionId(sq, cwd: cwd) {
        case .resolved(let rec):
            resolvedSessionId = rec.id
            let curEnc = encodeClaudeProjectDir(cwd)
            if rec.projectDirName != curEnc, let rcwd = rec.cwd,
               FileManager.default.fileExists(atPath: rcwd) {
                targetCwd = rcwd
            }
            FileHandle.standardError.write(Data("[cc-ask] session \(rec.shortId) (\(rec.id))\(targetCwd != nil ? " · cwd=\(targetCwd!)" : "")\n".utf8))
        case .passthrough(let uuid):
            resolvedSessionId = uuid
        case .ambiguous(let matches):
            FileHandle.standardError.write(Data("error: ambiguous session prefix '\(sq)' — matches \(matches.count) sessions:\n".utf8))
            for m in matches {
                let p = m.lastPrompt.map { "\"\($0)\"" } ?? ""
                FileHandle.standardError.write(Data("  \(m.shortId)  (\(m.id))  \(formatRelativeAge(m.updatedAt))  \(p)\n".utf8))
            }
            return 2
        case .notFound:
            FileHandle.standardError.write(Data("error: session '\(sq)' not found. Recent sessions:\n".utf8))
            for m in listProjectSessions(cwd: cwd, allProjects: false, includeWorktrees: true, limit: 6) {
                let p = m.lastPrompt.map { "\"\($0)\"" } ?? ""
                FileHandle.standardError.write(Data("  \(m.shortId)  (\(m.id))  \(formatRelativeAge(m.updatedAt))  \(p)\n".utf8))
            }
            return 1
        }
    }

    let nestedInClaudeTUI = (ProcessInfo.processInfo.environment["CLAUDECODE"] != nil)
    let shouldFork: Bool
    if forceFork {
        shouldFork = true
    } else if forcePersist {
        shouldFork = false
    } else if nestedInClaudeTUI && (resolvedSessionId != nil || useContinue) {
        // Inside an open TUI (`! cc-ask ...`), default to fork+ephemeral so live session files never collide.
        shouldFork = true
    } else {
        shouldFork = false
    }

    var argv: [String] = [claudeBin, "--settings", prof.pathOrError]
    if let m = modelOverride, m != "auto", m != "default", !m.isEmpty {
        argv += ["--model", m]
    }
    if let sid = resolvedSessionId {
        argv += ["--resume", sid]
    } else if useContinue {
        argv.append("--continue")
    }
    if shouldFork {
        if resolvedSessionId != nil || useContinue {
            argv.append("--fork-session")
        }
        argv.append("--no-session-persistence")
    }
    if skipPerms {
        argv.append("--dangerously-skip-permissions")
    }
    if outputJson {
        argv += ["--output-format", "json"]
    }
    argv.append("-p")
    if !prompt.isEmpty {
        argv.append(prompt)
    }

    if let dir = targetCwd {
        _ = FileManager.default.changeCurrentDirectoryPath(dir)
    }

    // Build clean child environment: strip nested CLAUDECODE marker and any stray shell auth/base overrides
    // so console-ask.json (`apiKeyHelper` -> Keychain) is guaranteed to win.
    var childEnv = ProcessInfo.processInfo.environment
    childEnv.removeValue(forKey: "CLAUDECODE")
    for k in [ENV_BASE, ENV_TOKEN, ENV_APIKEY] {
        childEnv.removeValue(forKey: k)
    }

    logEvent("console.ask", [
        "session": resolvedSessionId ?? (useContinue ? "continue" : "oneshot"),
        "fork": shouldFork,
        "nested": nestedInClaudeTUI,
        "model": modelOverride ?? (Store.load().modelFor?["console"] ?? "auto")
    ])

    let cArgs: [UnsafeMutablePointer<CChar>?] = argv.map { strdup($0) } + [nil]
    let cEnv: [UnsafeMutablePointer<CChar>?] = childEnv.map { strdup("\($0.key)=\($0.value)") } + [nil]
    execve(claudeBin, cArgs, cEnv)

    let err = String(cString: strerror(errno))
    FileHandle.standardError.write(Data("error: execve(\(claudeBin)) failed: \(err)\n".utf8))
    return 127
}

func preferredInstalledExe() -> String {
    let appBin = "/Applications/ClaudeAPISwitch.app/Contents/MacOS/claude-switch"
    if FileManager.default.isExecutableFile(atPath: appBin) { return appBin }
    return selfExe()
}

func installCLIShortcuts(targetDir: String? = nil) -> (ok: Bool, paths: [String], error: String?) {
    let dir = targetDir
        ?? ProcessInfo.processInfo.environment["CLAUDE_SWITCH_BIN_DIR"]
        ?? (Paths.home + "/.local/bin")
    ensureDir(dir)
    let exe = preferredInstalledExe()

    let wrappers: [(name: String, body: String)] = [
        ("cc-ask", "#!/bin/sh\nexec \"\(exe)\" ask \"$@\"\n"),
        ("claude-switch", "#!/bin/sh\nexec \"\(exe)\" \"$@\"\n")
    ]
    var written: [String] = []
    for w in wrappers {
        let p = dir + "/" + w.name
        do {
            try Data(w.body.utf8).write(to: URL(fileURLWithPath: p), options: .atomic)
            chmod(p, 0o755)
            written.append(p)
        } catch {
            return (false, written, "\(error)")
        }
    }
    logEvent("cli.install", ["dir": dir, "exe": exe])
    return (true, written, nil)
}
