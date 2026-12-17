import Foundation

/// `schema_version` of `policy --json`, counted apart from the `local` group's.
private let POLICY_SCHEMA_VERSION = 1

/// `policy` arguments (flags that carry a value, and flags that do not). `--json` is the only
/// one that does not edit the stored override.
private let POLICY_VALUED_FLAGS: Set<String> = ["--window", "--sessions", "--wait"]
private let POLICY_BOOL_FLAGS: Set<String> = ["--hard", "--soft", "--statusline", "--no-statusline", "--json"]
private let POLICY_KINDS: [BackendKind] = BackendKind.allCases.filter { $0 != .unknown }

/// True when `a` holds a flag that edits the stored override (every `policy` flag but `--json`).
private func policyEdits(_ a: LocalArgs) -> Bool {
    !a.values.isEmpty || !a.flags.subtracting(["--json"]).isEmpty
}

/// The one `[kind]` positional of `policy`, or nil for the default group. A usage error when
/// there is more than one positional, when it is not a backend kind, or when an edit flag comes
/// without a kind (an edit changes one backend's stored override, never a group of them).
private func policyKindArg(_ a: LocalArgs) throws(SessionFailure) -> String? {
    guard a.positional.count <= 1 else {
        throw SessionFailure(.usage, "unexpected argument: \(a.positional.dropFirst().joined(separator: " "))")
    }
    guard let kind = a.positional.first else {
        guard !policyEdits(a) else {
            throw SessionFailure(.usage, "a flag that edits the stored policy needs a <kind>",
                                 candidates: POLICY_KINDS.map(\.rawValue))
        }
        return nil
    }
    guard let known = BackendKind(rawValue: kind), POLICY_KINDS.contains(known) else {
        throw SessionFailure(.usage, "unknown kind: \(kind)", candidates: POLICY_KINDS.map(\.rawValue))
    }
    return kind
}

/// `lmstudio token set [--token K | --stdin] | show | clear`: LM Studio's API token in the Keychain
/// (`KeychainItem.lmstudio`). `show` says only whether one is stored. Usage errors exit 64 with the
/// message on stderr (`fail`); a Keychain write or delete that fails exits 73.
private func lmstudioTokenMain(_ rest: [String]) -> Int32 {
    let subs = ["set", "show", "clear"]
    let a: LocalArgs
    do throws(SessionFailure) {
        guard rest.first == "token" else {
            throw SessionFailure(.usage, "usage: lmstudio token set [--token K | --stdin] | show | clear")
        }
        a = try parseLocalArgs(Array(rest.dropFirst()), valued: ["--token"], flags: ["--stdin"])
        guard a.positional.count == 1, subs.contains(a.positional[0]) else {
            throw SessionFailure(.usage, "lmstudio token needs one of set, show, clear", candidates: subs)
        }
        guard a.positional[0] == "set" || (a.values.isEmpty && a.flags.isEmpty) else {
            throw SessionFailure(.usage, "--token and --stdin belong to lmstudio token set")
        }
    } catch let e {
        return fail(e, command: "lmstudio token", json: false)
    }
    let item = KeychainItem.lmstudio
    let rewrite = "sessions started with claude-switch run lmstudio use it; for a --settings profile run: claude-switch profile lmstudio"
    switch a.positional[0] {
    case "set":
        var token = a.values["--token"]
        if token == nil && (a.flags.contains("--stdin") || isatty(STDIN_FILENO) == 0) {
            let d = FileHandle.standardInput.readDataToEndOfFile()
            token = String(data: d, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let t = token, !t.isEmpty else {
            return fail(SessionFailure(.usage, "lmstudio token set needs --token K or --stdin with a token"),
                        command: "lmstudio token", json: false)
        }
        guard writeKeychainKey(item, t) else {
            return fail(SessionFailure(.cannotWrite, "cannot store the token in the Keychain (\(item.rawValue))"),
                        command: "lmstudio token", json: false)
        }
        logEvent("lmstudio.token.set")
        print("stored in the Keychain (\(item.rawValue)); " + rewrite)
        return 0
    case "show":
        let stored = readKeychainKey(item) != nil
        print("lmstudio token: " + (stored ? "stored (Keychain \(item.rawValue))" : "none"))
        return stored ? 0 : 1
    default:
        guard deleteKeychainKey(item) else {
            return fail(SessionFailure(.cannotWrite, "cannot remove the token from the Keychain (\(item.rawValue))"),
                        command: "lmstudio token", json: false)
        }
        logEvent("lmstudio.token.clear")
        print("cleared; " + rewrite)
        return 0
    }
}

/// Applies the edit flags of `policy` to `ov`.
private func applyPolicyFlags(_ a: LocalArgs, to ov: inout BackendPolicy) throws(SessionFailure) {
    if let w = a.values["--window"] {
        if w == "auto" || w == "off" { ov.compactWindow = nil; ov.autoWindow = (w == "off") }
        else if let v = parseTokenAmount(w) { ov.compactWindow = v }
        else { throw SessionFailure(.usage, "bad --window: \(w)", candidates: ["auto", "off", "<tokens, e.g. 120k>"]) }
    }
    if let n = a.values["--sessions"] {
        guard let v = Int(n) else { throw SessionFailure(.usage, "bad --sessions: \(n) (integer)") }
        ov.sessions = max(1, v)
    }
    if let n = a.values["--wait"] {
        guard let v = Int(n) else { throw SessionFailure(.usage, "bad --wait: \(n) (seconds, integer)") }
        ov.coldPrefillSeconds = max(0, v)
    }
    if a.flags.contains("--hard") { ov.hard = true }
    if a.flags.contains("--soft") { ov.hard = false }
    if a.flags.contains("--no-statusline") { ov.statusLine = false }
    if a.flags.contains("--statusline") { ov.statusLine = true }
}

func cliMain(_ args: [String]) -> Int32 {
    func opt(_ name: String) -> String? {
        if let i = args.firstIndex(of: name), i + 1 < args.count { return args[i + 1] }
        return nil
    }
    let cmd = args[0]
    let rest = Array(args.dropFirst())

    switch cmd {
    case "status":
        let st = gatherStatus()
        if args.contains("--json") {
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
        } else {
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
        return 0

    case "list":
        var kinds = ["official", "console", "hybrid", "lmstudio", "strata", "omlx"]
        if Store.load().custom?.base.isEmpty == false { kinds.append("custom") }
        for k in kinds { print(k) }
        return 0

    case MANAGED_KEY_HELPER_ARG:
        guard let k = readKeychainKey(.console), !k.isEmpty else { return 1 }
        print(k)
        return 0

    case BACKEND_KEY_HELPER_ARG:
        // Claude Code sends this command's stdout as the key, so stdout carries the key or
        // nothing. The usage line goes to stderr.
        let withEndpoint = rest.count == 3 && rest[1] == BACKEND_KEY_FOR_ARG
        guard rest.count == 1 || withEndpoint, let kind = BackendKind(rawValue: rest[0]) else {
            FileHandle.standardError.write(Data(
                "usage: \(BACKEND_KEY_HELPER_ARG) omlx|strata|custom|lmstudio \(BACKEND_KEY_FOR_ARG) <base URL>\n".utf8))
            return 2
        }
        do throws(BackendKeyRefusal) {
            print(try backendKey(kind, for: withEndpoint ? rest[2] : nil))
            return 0
        } catch let e {
            FileHandle.standardError.write(Data((e.message + "\n").utf8))
            return 1
        }

    case MANAGED_MCP_ARG:
        return mcpServerMain()

    case "ask":
        return askMain(rest)

    case "sessions":
        return sessionsMain(rest)

    case "local":
        return localMain(rest)

    case "install-cli":
        let res = installCLIShortcuts(targetDir: opt("--dir"))
        guard res.ok else {
            print("failed to install CLI shortcuts: \(res.error ?? "unknown")")
            return 1
        }
        for p in res.paths { print("installed: \(p)") }
        return 0

    case "console":
        // console set [--key K | --stdin] [--model id] | show | clear
        switch rest.first ?? "show" {
        case "set":
            var rawKey = opt("--key")
            if rawKey == nil && (args.contains("--stdin") || isatty(STDIN_FILENO) == 0) {
                let d = FileHandle.standardInput.readDataToEndOfFile()
                rawKey = String(data: d, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if let k = rawKey, !k.isEmpty {
                guard writeKeychainKey(.console, k) else {
                    print("failed to store Console API key in Keychain")
                    return 1
                }
                invalidateConsoleCache()
            } else if readKeychainKey(.console) == nil {
                print("usage: console set [--key K | --stdin] [--model id|auto]")
                return 2
            }
            if let m = opt("--model") {
                if m == "auto" || m == "default" || m.isEmpty {
                    Store.setModel(kind: "console", model: nil)
                } else {
                    Store.setModel(kind: "console", model: m)
                }
            }
            let curKey = readKeychainKey(.console) ?? ""
            logEvent("console.set", ["key": curKey, "model": opt("--model") ?? ""])
            let b = discoverConsole(cfg: Store.load(), forceRefresh: true)
            print("console keychain: \(maskSecret(curKey))  base: \(b.base ?? "")")
            guard b.serving else { print(T("note.console.down")); return 1 }
            print("serving: \(b.models.count) models")
            for m in b.models.prefix(12) {
                let ctx = m.ctx.map { " ctx=\($0)" } ?? ""
                print("  " + m.id + ctx)
            }
            return 0
        case "show":
            guard let k = readKeychainKey(.console), !k.isEmpty else { print("no console key in Keychain"); return 1 }
            print("keychain: \(maskSecret(k))")
            print("base: \(Paths.consoleBase)")
            print("model: \(Store.load().modelFor?["console"] ?? "auto")")
            return 0
        case "clear":
            clearConsoleKey()
            print("cleared")
            return 0
        default:
            print("usage: console set [--key K | --stdin] [--model id|auto] | show | clear")
            return 2
        }

    case "lmstudio":
        return lmstudioTokenMain(rest)

    case "custom":
        // custom set --base URL [--token K] [--model id] [--title NAME] | show | clear
        switch rest.first ?? "show" {
        case "set":
            guard let rawBase = opt("--base") else {
                print("usage: custom set --base URL [--token K] [--model id] [--title NAME]"); return 2
            }
            var c = CustomEndpoint(title: opt("--title"),
                                   base: rawBase.trimmingCharacters(in: .whitespaces), model: opt("--model"))
            // Claude Code appends /v1/messages itself, so a trailing /v1 would double it.
            while c.base.hasSuffix("/v1") { c.base = String(c.base.dropLast(3)) }
            if c.base.isEmpty { print("empty --base"); return 2 }
            let token = opt("--token")
            if let failure = Store.setCustom(c, token: token) { print(failure); return 1 }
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
        case "show":
            guard let c = Store.load().custom, !c.base.isEmpty else { print("no custom endpoint"); return 1 }
            // Empty fields are skipped: the menu label and the model are optional.
            if let t = c.title, !t.isEmpty { print("title: \(t)") }
            print("base: \(c.base)")
            print("token: " + (readKeychainKey(.custom).map { "keychain " + maskSecret($0) } ?? ""))
            if let m = c.model, !m.isEmpty { print("model: \(m)") }
            return 0
        case "clear":
            if let failure = Store.setCustom(nil, token: nil) { print(failure); return 1 }
            logEvent("custom.clear")
            print("cleared")
            return 0
        default:
            print("usage: custom set --base URL [--token K] [--model id] [--title NAME] | show | clear")
            return 2
        }

    case "switch":
        guard let target = rest.first, let kind = BackendKind(rawValue: target) else {
            print("usage: switch official|console|hybrid|lmstudio|strata|custom|omlx [--model id|auto] [--no-autostart]"); return 2
        }
        let r = selectBackend(kind, model: opt("--model"), autoStart: !args.contains("--no-autostart"))
        print(r.message)
        return r.ok ? 0 : 1

    case "run":
        return runMain(rest)

    case "models":
        guard let target = rest.first, let kind = BackendKind(rawValue: target) else {
            print("usage: models console|hybrid|lmstudio|strata|custom|omlx"); return 2
        }
        guard let b = backendFor(kind), b.serving else { print("not serving"); return 1 }
        for m in b.models {
            let ctx = m.ctx.map { " n_ctx=\($0)" } ?? ""
            let al = m.aliases.isEmpty ? "" : " aliases=\(m.aliases.joined(separator: ","))"
            print(m.id + ctx + al)
        }
        return 0

    case "check":
        guard let target = rest.first, let kind = BackendKind(rawValue: target) else {
            print("usage: check official|console|hybrid|lmstudio|strata|custom|omlx"); return 2
        }
        if kind == .official {
            let kc = runProcess("/usr/bin/security",
                ["find-generic-password", "-s", "Claude Safe Storage"], timeout: 5)
            print("official: keychain credential " + (kc.code == 0 ? "found" : "MISSING"))
            return kc.code == 0 ? 0 : 1
        }
        let r = checkBackend(kind)
        print(r.message)
        return r.ok ? 0 : 1

    case "profile":
        guard let target = rest.first, let kind = BackendKind(rawValue: target) else {
            print("usage: profile console|hybrid|lmstudio|strata|custom|omlx [--model id] [--statusline|--no-statusline]\n"
                  + "       profile omlx [--tier opus|sonnet|haiku] [--opus id] [--sonnet id] [--haiku id]\n"
                  + "       profile omlx --tool codex [--model id]"); return 2
        }
        guard let tool = SessionTool(rawValue: opt("--tool") ?? "claude") else {
            print("bad --tool: \(opt("--tool") ?? "") (claude|codex)"); return 2
        }
        // Same function as `local command` (docs/04 4.5.1); this front end keeps its own output.
        var req = SessionRequest(kind: kind, tool: tool, model: opt("--model"))
        if tool == .claude {
            req.statusLine = args.contains("--no-statusline") ? false : (args.contains("--statusline") ? true : nil)
        }
        if tool == .claude && kind == .omlx {
            guard let tier = OMLXTier(rawValue: opt("--tier") ?? "opus") else {
                print("bad --tier: \(opt("--tier") ?? "") (opus|sonnet|haiku)"); return 2
            }
            req.tier = tier
            for t in OMLXTier.allCases { req.overrides[t] = opt("--" + t.rawValue) }
        }
        if tool == .codex, let refused = codexOffered(kind) { print(refused.message); return 1 }
        let p: SessionProfile
        do {
            p = try writeSessionProfile(req, source: discoverForSession(kind))
        } catch let e {
            let unwritten = tool == .claude && e.code != .usage
            print(unwritten ? "cannot write profile (backend not serving?)" : e.message)
            return 1
        }
        if tool == .codex {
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

    case "policy":
        // policy [kind] [--window 120k] [--sessions N] [--wait S] [--hard|--soft] [--json]
        let json = args.contains("--json")
        let parsed: LocalArgs
        let kindArg: String?
        do {
            parsed = try parseLocalArgs(rest, valued: POLICY_VALUED_FLAGS, flags: POLICY_BOOL_FLAGS)
            kindArg = try policyKindArg(parsed)
        } catch let e {
            return fail(e, command: "policy", json: json, schemaVersion: POLICY_SCHEMA_VERSION)
        }
        var kinds: [BackendKind] = kindArg.flatMap { BackendKind(rawValue: $0) }.map { [$0] } ?? [.strata, .lmstudio]
        if kindArg == nil && Store.load().custom?.base.isEmpty == false { kinds.append(.custom) }
        // flags edit the stored override before printing; the loop saves only for one named kind
        for kind in kinds where policyEdits(parsed) {
            var ov = Store.policy(kind)
            do {
                try applyPolicyFlags(parsed, to: &ov)
            } catch let e {
                return fail(e, command: "policy", json: json, schemaVersion: POLICY_SCHEMA_VERSION)
            }
            Store.setPolicy(kind, ov)
        }
        // --json prints one document after the loop: one `backends` entry per kind, also for one kind.
        var entries: [[String: Any]] = []
        for kind in kinds {
            let p = policyFor(kind)
            if args.contains("--json") {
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
        if args.contains("--json") {
            emitJSON(["schema_version": POLICY_SCHEMA_VERSION, "command": "policy", "backends": entries])
        }
        return 0

    case "statusline":
        return statuslineMain()

    case "watch":
        let mins = Int(opt("--minutes") ?? "") ?? 120
        let live = Watch.live()
        let seen = scanSessions(minutes: mins)
        var rows: [SessionLoad] = live
        for s in seen where !rows.contains(where: { $0.project == s.project && abs($0.used - s.used) < 4096 }) {
            rows.append(s)
        }
        rows.sort { $0.used > $1.used }
        if args.contains("--json") {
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

    default:
        printUsage()
        return 2
    }
}

func printUsage() {
    print(T("cli.usage"))
}
