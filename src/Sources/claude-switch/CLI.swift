import Foundation

/// `schema_version` of `policy --json`, counted apart from the `local` group's.
let POLICY_SCHEMA_VERSION = 1

/// True when `a` holds a flag that edits the stored override (every `policy` flag but `--json`).
private func policyEdits(_ a: ParsedArgs) -> Bool {
    !a.values.isEmpty || !a.flags.subtracting(["--json"]).isEmpty
}

/// The text the two Keychain token commands print after a change.
private let LMSTUDIO_REWRITE = "sessions started with claude-switch run lmstudio use it; for a --settings profile run: claude-switch profile lmstudio"

/// A token from `--token`, else from stdin when `--stdin` is given or stdin is not a terminal.
private func tokenArg(_ a: ParsedArgs, _ flag: String) -> String? {
    if let t = a.values[flag] { return t }
    guard a.flags.contains("--stdin") || isatty(STDIN_FILENO) == 0 else { return nil }
    let d = FileHandle.standardInput.readDataToEndOfFile()
    return String(data: d, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
}

/// Applies the edit flags of `policy` to `ov`.
private func applyPolicyFlags(_ a: ParsedArgs, to ov: inout BackendPolicy) throws(SessionFailure) {
    if let w = a.values["--window"] {
        if w == "auto" || w == "off" { ov.compactWindow = nil; ov.autoWindow = (w == "off") }
        else if let v = parseTokenAmount(w) { ov.compactWindow = v }
        else { throw SessionFailure(.usage, "bad --window: \(w)", candidates: ["auto", "off", "<tokens, e.g. 120k>"]) }
    }
    if a.values["--sessions"] != nil { ov.sessions = max(1, try intValue(a, "--sessions", fallback: 1, unit: "sessions")) }
    if a.values["--wait"] != nil { ov.coldPrefillSeconds = max(0, try intValue(a, "--wait", fallback: 0, unit: "seconds")) }
    if a.flags.contains("--hard") { ov.hard = true }
    if a.flags.contains("--soft") { ov.hard = false }
    if a.flags.contains("--no-statusline") { ov.statusLine = false }
    if a.flags.contains("--statusline") { ov.statusLine = true }
}


/// The CLI entry: finds the command in `CLICommand`, parses its arguments with its `spec`, runs
/// it, and reports a thrown failure through `fail` (card k47). A usage error exits 64.
func cliMain(_ args: [String]) -> Int32 {
    let found: (command: CLICommand, rest: [String])
    do throws(SessionFailure) {
        found = try CLICommand.find(args)
    } catch let e {
        let json = args.contains("--json") || args.contains("--format=json")
            || zip(args, args.dropFirst()).contains { $0 == "--format" && $1 == "json" }
        return fail(e, command: CLICommand.group(of: args).joined(separator: " "), json: json)
    }
    let spec = found.command.spec
    let json = spec.wantsJSON(found.rest)
    do throws(SessionFailure) {
        return try runCommand(found.command, try parseArgs(found.rest, spec))
    } catch let e {
        return fail(e, command: found.command.rawValue, json: json, schemaVersion: spec.schemaVersion)
    }
}

private func runCommand(_ command: CLICommand, _ a: ParsedArgs) throws(SessionFailure) -> Int32 {
    switch command {
    case .help:
        printUsage()
        return 0
    case .status:
        statusMain(json: a.flags.contains("--json"))
        return 0
    case .list:
        let declared = Store.load().custom?.base.isEmpty == false
        for k in BackendKind.named where k != .custom || declared { print(k.rawValue) }
        return 0
    case .keychainKey:
        guard let k = readKeychainKey(.console), !k.isEmpty else { return 1 }
        print(k)
        return 0
    case .backendKey:
        // Claude Code sends this command's stdout as the key, so stdout carries the key or
        // nothing. Usage errors and refusals go to stderr.
        let kind = try requiredKind(a)
        do throws(BackendKeyRefusal) {
            print(try backendKey(kind, for: a.values[BACKEND_KEY_FOR_ARG]))
            return 0
        } catch let e {
            FileHandle.standardError.write(Data((e.message + "\n").utf8))
            return 1
        }
    case .mcpServer:
        return mcpServerMain()
    case .ask:
        return try askMain(a)
    case .sessions:
        return try sessionsMain(a)
    case .installCLI:
        let res = installCLIShortcuts(targetDir: a.values["--dir"])
        guard res.ok else { throw SessionFailure(.cannotWrite, "failed to install CLI shortcuts: \(res.error ?? "unknown")") }
        for p in res.paths { print("installed: \(p)") }
        return 0
    case .consoleSet:
        return try consoleSet(a)
    case .consoleShow:
        guard let k = readKeychainKey(.console), !k.isEmpty else { print("no console key in Keychain"); return 1 }
        print("keychain: \(maskSecret(k))")
        print("base: \(Paths.consoleBase)")
        print("model: \(Store.load().modelFor?[BackendKind.console.rawValue] ?? "auto")")
        return 0
    case .consoleClear:
        clearConsoleKey()
        print("cleared")
        return 0
    case .customSet:
        return try customSet(a)
    case .customShow:
        guard let c = Store.load().custom, !c.base.isEmpty else { print("no custom endpoint"); return 1 }
        // Empty fields are skipped: the menu label and the model are optional.
        if let t = c.title, !t.isEmpty { print("title: \(t)") }
        print("base: \(c.base)")
        print("token: " + (readKeychainKey(.custom).map { "keychain " + maskSecret($0) } ?? ""))
        if let m = c.model, !m.isEmpty { print("model: \(m)") }
        return 0
    case .customClear:
        if let failure = Store.setCustom(nil, token: nil) { throw SessionFailure(.cannotWrite, failure) }
        logEvent("custom.clear")
        print("cleared")
        return 0
    case .lmstudioTokenSet:
        let item = KeychainItem.lmstudio
        guard let t = tokenArg(a, "--token"), !t.isEmpty else {
            throw SessionFailure(.usage, "lmstudio token set needs --token K or --stdin with a token")
        }
        guard writeKeychainKey(item, t) else { throw SessionFailure(.cannotWrite, item.writeFailure) }
        logEvent("lmstudio.token.set")
        print("stored in the Keychain (\(item.rawValue)); " + LMSTUDIO_REWRITE)
        return 0
    case .lmstudioTokenShow:
        let item = KeychainItem.lmstudio
        let stored = readKeychainKey(item) != nil
        print("lmstudio token: " + (stored ? "stored (Keychain \(item.rawValue))" : "none"))
        return stored ? 0 : 1
    case .lmstudioTokenClear:
        let item = KeychainItem.lmstudio
        guard deleteKeychainKey(item) else { throw SessionFailure(.cannotWrite, item.deleteFailure) }
        logEvent("lmstudio.token.clear")
        print("cleared; " + LMSTUDIO_REWRITE)
        return 0
    case .switchBackend:
        let r = selectBackend(try requiredKind(a), model: a.values["--model"],
                              autoStart: !a.flags.contains("--no-autostart"))
        print(r.message)
        return r.ok ? 0 : 1
    case .run:
        return try runMain(a)
    case .models:
        let b = discoverForSession(try requiredKind(a)).backend
        guard b.present else { throw absentFailure(b) }
        guard b.serving else { throw notServingFailure(b) }
        for m in b.models {
            let ctx = m.ctx.map { " n_ctx=\($0)" } ?? ""
            let al = m.aliases.isEmpty ? "" : " aliases=\(m.aliases.joined(separator: ","))"
            print(m.id + ctx + al)
        }
        return 0
    case .check:
        let kind = try requiredKind(a)
        if kind == .official {
            let kc = runProcess("/usr/bin/security",
                ["find-generic-password", "-s", "Claude Safe Storage"], timeout: 5)
            print("official: keychain credential " + (kc.code == 0 ? "found" : "MISSING"))
            return kc.code == 0 ? 0 : 1
        }
        let r = try checkBackend(discoverForSession(kind))
        print(r.message)
        return r.ok ? 0 : 1
    case .profile:
        return try profileMain(a)
    case .policy:
        return try policyMain(a)
    case .statusline:
        return statuslineMain()
    case .watch:
        return try watchMain(a)
    case .localStatus:
        return try localStatus(a)
    case .localCommand:
        return try localCommand(a)
    case .localRun:
        return try localRun(a)
    case .localCheck:
        return localCheck(a)
    }
}

private func statusMain(json: Bool) {
    let st = gatherStatus()
    guard !json else {
        var backends: [[String: Any]] = []
        for b in st.backends {
            backends.append([
                "kind": b.kind.rawValue, "title": b.title,
                "present": b.present, "serving": b.serving,
                "base": b.base ?? "", "model": b.model ?? "",
                "token": b.token.map { maskSecret($0) } ?? "",
                "models": b.models.map { m in
                    var d: [String: Any] = ["id": m.id]
                    if let c = m.ctx { d["n_ctx"] = c }
                    return d
                },
                "notes": b.notes
            ])
        }
        func selection(_ s: BackendSelection) -> [String: Any] {
            ["kind": s.kind.rawValue, "model": s.model ?? "", "base": s.base ?? ""]
        }
        let out: [String: Any] = [
            "selected": selection(st.selected),
            "current": selection(st.current),
            "leftovers": st.leftovers.names,
            "backends": backends
        ]
        if let d = try? JSONSerialization.data(withJSONObject: out,
                options: [.prettyPrinted, .withoutEscapingSlashes]) {
            print(String(data: d, encoding: .utf8) ?? "")
        }
        return
    }
    func line(_ s: BackendSelection) -> String {
        ([s.kind.rawValue] + [s.model, s.base].compactMap { $0 }).joined(separator: " · ")
    }
    print("selected: \(line(st.selected))  (claude-switch run)")
    print("current: \(line(st.current))  (claude without options)")
    if !st.leftovers.names.isEmpty {
        print(T("leftover.title"))
        for n in st.leftovers.names { print("  - \(n)") }
        print("  " + T("leftover.remove"))
        for step in st.leftovers.removalSteps { print("    \(step)") }
    }
    for b in st.backends {
        print(String(format: "  %-10@ %@", b.kind.rawValue as NSString,
              (b.serving ? "serving" : (b.present ? "stopped" : "absent"))))
        if let base = b.base { print("     base: \(base)") }
        for m in b.models.prefix(12) {
            let ctx = m.ctx.map { " (\($0) ctx)" } ?? ""
            print("     model: \(m.id)\(ctx)")
        }
        for n in b.notes { print("     note: \(n)") }
    }
}

/// `console set [--key K | --stdin] [--model id|auto]`.
private func consoleSet(_ a: ParsedArgs) throws(SessionFailure) -> Int32 {
    if let k = tokenArg(a, "--key"), !k.isEmpty {
        guard writeKeychainKey(.console, k) else {
            throw SessionFailure(.cannotWrite, "failed to store Console API key in Keychain")
        }
        invalidateConsoleCache()
    } else if readKeychainKey(.console) == nil {
        throw SessionFailure(.usage, "console set needs --key K or --stdin with a key (none is stored)")
    }
    let console = BackendKind.console.rawValue
    if let m = a.values["--model"] {
        Store.setModel(kind: console, model: (m == "auto" || m == "default" || m.isEmpty) ? nil : m)
    }
    let curKey = readKeychainKey(.console) ?? ""
    logEvent("console.set", ["key": curKey, "model": a.values["--model"] ?? ""])
    let b = discoverConsole(cfg: Store.load(), forceRefresh: true)
    print("console keychain: \(maskSecret(curKey))  base: \(b.base ?? "")")
    guard b.serving else { print(T("note.console.down")); return 1 }
    print("serving: \(b.models.count) models")
    for m in b.models.prefix(12) {
        let ctx = m.ctx.map { " ctx=\($0)" } ?? ""
        print("  " + m.id + ctx)
    }
    return 0
}

/// `custom set --base URL [--token K] [--model id] [--title NAME]`.
private func customSet(_ a: ParsedArgs) throws(SessionFailure) -> Int32 {
    guard let rawBase = a.values["--base"] else { throw SessionFailure(.usage, "custom set needs --base URL") }
    var c = CustomEndpoint(title: a.values["--title"],
                           base: rawBase.trimmingCharacters(in: .whitespaces), model: a.values["--model"])
    // Claude Code appends /v1/messages itself, so a trailing /v1 would double it.
    while c.base.hasSuffix("/v1") { c.base = String(c.base.dropLast(3)) }
    guard !c.base.isEmpty else { throw SessionFailure(.usage, "empty --base") }
    let token = a.values["--token"]
    if let failure = Store.setCustom(c, token: token) { throw SessionFailure(.cannotWrite, failure) }
    logEvent("custom.set", ["base": c.base, "token": token ?? "", "model": c.model ?? ""])
    let b = discoverCustom(cfg: Store.load())
    print("declared: \(b.title) \(b.base ?? "")")
    guard b.serving else { print(T("note.custom.down")); return 1 }
    print("serving: \(b.models.count) models")
    for m in b.models.prefix(12) {
        let ctx = m.ctx.map { " n_ctx=\($0)" } ?? ""
        print("  " + m.id + ctx)
    }
    return 0
}

/// `profile <kind>`: the request of `sessionRequest`, the function `local command` uses (docs/04
/// 4.5.1); this front end keeps its own output. A failure is the `SessionFailure` itself.
private func profileMain(_ a: ParsedArgs) throws(SessionFailure) -> Int32 {
    let kind = try requiredKind(a)
    let req = try sessionRequest(kind: kind, a)
    let p = try writeSessionProfile(req, source: discoverForSession(kind))
    if req.tool == .codex {
        print(p.path)
        print(["codex", "-p", p.codexName ?? ""].joined(separator: " "))
        print("  model \(p.model ?? "")")
        return 0
    }
    guard let pol = p.policy else { return 1 }
    print(p.path)
    print(claudeCommandLine(p.claudeOptions))
    print("  " + policyLine(pol) + "  (" + pol.windowReason + ")")
    for w in pol.warnings { print("  " + (w.level == .danger ? "⛔ " : "⚠ ") + w.text) }
    return 0
}

/// `policy [kind] [--window 120k] [--sessions N] [--wait S] [--hard|--soft] [--json]`.
private func policyMain(_ a: ParsedArgs) throws(SessionFailure) -> Int32 {
    // An edit changes one backend's stored override, never a group of them.
    if a.kind == nil && policyEdits(a) {
        throw SessionFailure(.usage, "a flag that edits the stored policy needs a <kind>",
                             candidates: BackendKind.named.map(\.rawValue))
    }
    let json = a.flags.contains("--json")
    var kinds: [BackendKind] = a.kind.map { [$0] } ?? [.strata, .lmstudio]
    if a.kind == nil && Store.load().custom?.base.isEmpty == false { kinds.append(.custom) }
    // flags edit the stored override before printing; the loop saves only for one named kind
    for kind in kinds where policyEdits(a) {
        var ov = Store.policy(kind)
        try applyPolicyFlags(a, to: &ov)
        Store.setPolicy(kind, ov)
    }
    // --json prints one document after the loop: one `backends` entry per kind, also for one kind.
    var entries: [[String: Any]] = []
    for kind in kinds {
        let p = policyFor(kind)
        if json {
            var d: [String: Any] = [
                "kind": kind.rawValue, "model": p.model ?? "",
                "compact_window": p.compactWindow ?? 0, "reason": p.windowReason,
                "model_window": p.modelWindow ?? 0, "sessions": p.sessions,
                "cold_prefill_seconds": p.coldPrefillSeconds, "hard": p.hard,
                "warnings": p.warnings.map { ["level": $0.level == .danger ? "danger" : ($0.level == .caution ? "caution" : "info"), "text": $0.text] }
            ]
            if let r = p.resident {
                d["resident"] = [
                    "cap_mib": r.capMib ?? 0, "slots": r.slots ?? 0,
                    "bytes_per_token": r.bytesPerToken ?? 0,
                    "prefill_tok_s": r.prefillTps ?? 0,
                    "budget_tokens": r.budgetTokens ?? 0,
                    "parked": r.parkedConvs ?? 0, "evictions": r.evictions ?? 0,
                    "log": r.logPath
                ]
            }
            entries.append(d)
            continue
        }
        print("\(kind.rawValue): \(policyLine(p))  [\(p.windowReason)]")
        var pub: [String] = []
        if let w = p.compactWindow {
            pub.append((p.hard ? "env " + ENV_ACWINDOW + "=" : "settings autoCompactWindow=") + String(w))
        } else { pub.append("compact window: untouched (warn only)") }
        if let mw = p.modelWindow { pub.append("env " + ENV_MAXCTX + "=" + String(mw)) }
        print("  publish: " + pub.joined(separator: " + "))
        if let uw = p.userWindow { print("  your settings.json window: " + fmtTokens(uw)) }
        for w in p.warnings { print("  " + (w.level == .danger ? "⛔ " : "⚠ ") + w.text) }
    }
    if json {
        emitJSON(["schema_version": POLICY_SCHEMA_VERSION, "command": CLICommand.policy.rawValue, "backends": entries])
    }
    return 0
}

/// `watch [--minutes N] [--json]`.
private func watchMain(_ a: ParsedArgs) throws(SessionFailure) -> Int32 {
    let mins = try intValue(a, "--minutes", fallback: 120, unit: "minutes")
    let live = Watch.live()
    let seen = scanSessions(minutes: mins)
    var rows: [SessionLoad] = live
    for s in seen where !rows.contains(where: { $0.project == s.project && abs($0.used - s.used) < 4096 }) {
        rows.append(s)
    }
    rows.sort { $0.used > $1.used }
    if a.flags.contains("--json") {
        let arr: [[String: Any]] = rows.map {
            var d: [String: Any] = [
                "project": $0.project, "model": $0.model, "used": $0.used,
                "window": $0.window ?? 0, "budget": $0.budget ?? 0,
                "at": ISO8601DateFormatter().string(from: $0.at),
                "source": $0.window == nil ? "transcript" : "statusline"
            ]
            if let c = $0.costUsd { d["cost_usd"] = c }
            return d
        }
        if let data = try? JSONSerialization.data(withJSONObject: arr, options: [.prettyPrinted]) {
            print(String(data: data, encoding: .utf8) ?? "")
        }
        return 0
    }
    if let r = strataResidency() {
        print("engine: cap \(r.capMib.map(String.init) ?? "?") MiB, slots \(r.slots.map(String.init) ?? "?"), "
              + "\(r.bytesPerToken.map { "\(Int($0/1024)) kB/token" } ?? "?"), "
              + "cold \(r.prefillTps.map { "\(Int($0)) tok/s" } ?? "?")")
        print("resident budget: \(fmtTokens(r.budgetTokens)) tokens "
              + "(parked \(r.parkedConvs.map(String.init) ?? "?") conversations, evictions \(r.evictions.map(String.init) ?? "?"))")
    }
    if rows.isEmpty { print("no active sessions in the last \(mins) min") }
    for s in rows.prefix(15) {
        var line = "  " + s.project + "  " + fmtTokens(s.used)
        if let w = s.window { line += "/" + fmtTokens(w) }
        if let b = s.budget { line += " budget " + fmtTokens(b) }
        if let pct = s.pctBudget {
            line += " (" + String(Int(pct)) + "%)"
            if pct >= 100 { line += " ⛔ /compact now" } else if pct >= 80 { line += " ⚠" }
        }
        if !s.model.isEmpty { line += "  " + s.model }
        if let c = s.costUsd, c > 0 { line += String(format: "  $%.2f", c) }
        print(line)
    }
    return 0
}

/// `help`. The kind lists of the text come from `BackendKind`.
func printUsage() {
    print(T("cli.usage")
        .replacingOccurrences(of: "{kinds}", with: BackendKind.named.map(\.rawValue).joined(separator: "|"))
        .replacingOccurrences(of: "{local kinds}", with: BackendKind.local.map(\.rawValue).joined(separator: "|")))
}
