import Foundation

// MARK: - command table and argument parser (card k47)
//
// Every subcommand is one `CLICommand` case, and its `spec` declares the arguments it takes.
// `cliMain` finds the command (`CLICommand.find`), parses the rest with `parseArgs`, and reports
// every usage error through `fail`: exit 64, the message on stderr, or one JSON error document on
// stdout when the command was asked for JSON.

/// The subcommands. A raw value of several words is a subcommand of a group (`console set`).
enum CLICommand: String, CaseIterable {
    case help
    case status, list
    case switchBackend = "switch"
    case run, models, check, profile, policy
    case ask, sessions
    case installCLI = "install-cli"
    case consoleSet = "console set", consoleShow = "console show", consoleClear = "console clear"
    case customSet = "custom set", customShow = "custom show", customClear = "custom clear"
    case lmstudioTokenSet = "lmstudio token set", lmstudioTokenShow = "lmstudio token show",
         lmstudioTokenClear = "lmstudio token clear"
    case localStatus = "local status", localCommand = "local command", localRun = "local run",
         localCheck = "local check"
    case watch, statusline
    /// Claude Code runs these three: `apiKeyHelper` and the hybrid mode's MCP server.
    case keychainKey = "keychain-key", backendKey = "backend-key", mcpServer = "mcp-server"

    private var words: [String] { rawValue.split(separator: " ").map(String.init) }

    /// The group word alone runs this command (`console` is `console show`).
    private static let groupDefaults: [String: CLICommand] = ["console": .consoleShow, "custom": .customShow]

    /// The command `args` names and the arguments after its words. The longest raw value that
    /// `args` starts with wins. A group word with no subcommand it knows is a usage error that
    /// names the group's subcommands.
    static func find(_ args: [String]) throws(SessionFailure) -> (command: CLICommand, rest: [String]) {
        if args.first == "-h" || args.first == "--help" { return (.help, Array(args.dropFirst())) }
        let match = allCases.filter { Array(args.prefix($0.words.count)) == $0.words }
            .max { $0.words.count < $1.words.count }
        if let match { return (match, Array(args.dropFirst(match.words.count))) }
        if args.count == 1, let d = groupDefaults[args[0]] { return (d, []) }
        let g = group(of: args)
        var seen = Set<String>()
        let candidates = allCases.map(\.words)
            .filter { $0.count > g.count && Array($0.prefix(g.count)) == g }
            .map { $0[g.count] }
            .filter { seen.insert($0).inserted }
        let what = g.isEmpty ? "command" : "subcommand"
        throw SessionFailure(.usage, "unknown \(what): \(args.dropFirst(g.count).first ?? "(none)")",
                             candidates: candidates)
    }

    /// The longest group (the words before a subcommand, `lmstudio token`) that `args` starts with;
    /// empty when `args` names no group.
    static func group(of args: [String]) -> [String] {
        allCases.flatMap { c in (1..<max(1, c.words.count)).map { Array(c.words.prefix($0)) } }
            .filter { Array(args.prefix($0.count)) == $0 }
            .max { $0.count < $1.count } ?? []
    }

    var spec: ArgSpec {
        switch self {
        case .help, .list, .consoleShow, .consoleClear, .customShow, .customClear,
             .lmstudioTokenShow, .lmstudioTokenClear, .statusline, .keychainKey, .mcpServer:
            return ArgSpec()
        case .status:
            return ArgSpec(flags: ["--json"], json: .flag)
        case .switchBackend:
            return ArgSpec(valued: ["--model"], flags: ["--no-autostart"], kind: .required, kinds: BackendKind.named)
        case .run:
            return ArgSpec(kind: .optional, kinds: BackendKind.named, doubleDash: .passthrough,
                           extraHint: "claude arguments go after --")
        case .models:
            return ArgSpec(kind: .required, kinds: BackendKind.discovered)
        case .check:
            return ArgSpec(kind: .required, kinds: BackendKind.named)
        case .profile:
            return ArgSpec(valued: SESSION_VALUED, flags: ["--statusline", "--no-statusline"],
                           kind: .required, kinds: BackendKind.discovered)
        case .policy:
            return ArgSpec(valued: ["--window", "--sessions", "--wait"],
                           flags: ["--hard", "--soft", "--statusline", "--no-statusline", "--json"],
                           kind: .optional, kinds: BackendKind.named, json: .flag,
                           schemaVersion: POLICY_SCHEMA_VERSION)
        case .ask:
            return ArgSpec(valued: ["--session", "--model"],
                           flags: ["--help", "--list", "--all", "--continue", "--fork", "--persist", "--yolo", "--json"],
                           aliases: ["-s": "--session", "-r": "--session", "--resume": "--session", "-m": "--model",
                                     "-h": "--help", "-l": "--list", "-a": "--all", "-c": "--continue",
                                     "-f": "--fork", "-y": "--yolo", "--dangerously-skip-permissions": "--yolo"],
                           positional: Int.max, doubleDash: .positional, json: .flag)
        case .sessions:
            return ArgSpec(valued: ["--limit"], flags: ["--all", "--json"], aliases: ["-a": "--all"], json: .flag)
        case .installCLI:
            return ArgSpec(valued: ["--dir"])
        case .consoleSet:
            return ArgSpec(valued: ["--key", "--model"], flags: ["--stdin"])
        case .customSet:
            return ArgSpec(valued: ["--base", "--token", "--model", "--title"])
        case .lmstudioTokenSet:
            return ArgSpec(valued: ["--token"], flags: ["--stdin"])
        case .localStatus:
            return ArgSpec(valued: ["--kind"], flags: ["--serving", "--json"], kind: .optional,
                           kinds: BackendKind.local, kindFlag: "--kind", json: .flag)
        case .localCommand:
            return ArgSpec(valued: SESSION_VALUED.union(["--mode", "--format"]), kind: .required,
                           kinds: BackendKind.local, doubleDash: .passthrough, json: .format)
        case .localRun:
            return ArgSpec(valued: SESSION_VALUED.union(["-p", "--cwd"]), flags: ["--stdin"], kind: .required,
                           kinds: BackendKind.local, doubleDash: .passthrough)
        case .localCheck:
            return ArgSpec(valued: ["--tool", "--model", "--timeout"], flags: ["--json"], kind: .required,
                           kinds: BackendKind.local, json: .flag)
        case .watch:
            return ArgSpec(valued: ["--minutes"], flags: ["--json"], json: .flag)
        case .backendKey:
            // The kinds `backendKey` reads a key for are the local ones.
            return ArgSpec(valued: [BACKEND_KEY_FOR_ARG], kind: .required, kinds: BackendKind.local)
        }
    }
}

/// The flags of a session profile request: `profile`, `local command` and `local run`.
let SESSION_VALUED: Set<String> = ["--tool", "--tier", "--model", "--opus", "--sonnet", "--haiku"]

/// What one subcommand accepts.
struct ArgSpec {
    /// Where the `<kind>` comes from: the first positional (or `kindFlag`), or nowhere.
    enum KindArg { case none, required, optional }
    /// How a caller asks for JSON: `--json`, or `--format json`.
    enum JSONSwitch { case none, flag, format }
    /// What the words after `--` are: refused, given to a tool unchanged, or more positionals.
    enum DoubleDash { case refused, passthrough, positional }

    var valued: Set<String> = []
    var flags: Set<String> = []
    /// Other spellings of a flag, mapped to the name in `valued` or `flags`.
    var aliases: [String: String] = [:]
    var kind: KindArg = .none
    var kinds: [BackendKind] = []
    /// The valued flag that carries the kind, when it is not the first positional.
    var kindFlag: String? = nil
    /// Positionals allowed after the kind.
    var positional = 0
    var doubleDash: DoubleDash = .refused
    var json: JSONSwitch = .none
    /// `schema_version` of the command's own JSON document; nil is the `local` group's.
    var schemaVersion: Int? = nil
    /// Added to the "unexpected argument" error.
    var extraHint: String? = nil

    /// True when `word` is `--` or names one of this command's flags (`--x=v` by its `--x`). A valued
    /// flag does not take such a word as its value: `--model --no-autostart` lacks the model id. A
    /// value that has to look like a flag goes after `=` (`--model=--x`).
    func names(_ word: String) -> Bool {
        let head = word.split(separator: "=", maxSplits: 1).first.map(String.init) ?? word
        return word == "--" || valued.contains(head) || flags.contains(head) || aliases[head] != nil
    }

    /// True when `args` asks for JSON. Read before parsing, so a usage error is a JSON document too.
    func wantsJSON(_ args: [String]) -> Bool {
        let own = Array(args.prefix { $0 != "--" })
        switch json {
        case .none: return false
        case .flag: return own.contains("--json")
        case .format:
            if own.contains("--format=json") { return true }
            return zip(own, own.dropFirst()).contains { $0 == "--format" && $1 == "json" }
        }
    }
}

/// `args` split by an `ArgSpec`.
struct ParsedArgs {
    var kind: BackendKind? = nil
    var positional: [String] = []
    var values: [String: String] = [:]
    var flags: Set<String> = []
    /// Everything after `--` when the spec passes it through, given to the tool unchanged.
    var passthrough: [String] = []
}

/// Splits `args` by `spec`. A usage error (exit 64) for an unknown flag, a valued flag without
/// its value, a value on a flag that takes none, `--` where the command takes none, a kind the
/// command does not take, a missing required kind, and more positionals than the spec allows.
/// A valued flag takes the next word unless that word is `--` or one of the command's flag names
/// (`ArgSpec.names`), or the text after `=` (`--model=x`, `-s=abc`, `--model=--x`).
func parseArgs(_ args: [String], _ spec: ArgSpec) throws(SessionFailure) -> ParsedArgs {
    var out = ParsedArgs()
    var i = 0
    words: while i < args.count {
        let raw = args[i]
        i += 1
        if raw == "--" {
            let after = Array(args[i...])
            switch spec.doubleDash {
            case .passthrough: out.passthrough = after
            case .positional: out.positional += after
            case .refused: throw SessionFailure(.usage, "takes no -- arguments")
            }
            break words
        }
        guard raw.hasPrefix("-"), raw.count > 1 else {
            out.positional.append(raw)
            continue
        }
        let eq = raw.firstIndex(of: "=")
        let written = eq.map { String(raw[..<$0]) } ?? raw
        let name = spec.aliases[written] ?? written
        if spec.valued.contains(name) {
            if let eq {
                out.values[name] = String(raw[raw.index(after: eq)...])
                continue
            }
            guard i < args.count, !spec.names(args[i]) else {
                throw SessionFailure(.usage, "\(written) needs a value")
            }
            out.values[name] = args[i]
            i += 1
            continue
        }
        if spec.flags.contains(name) {
            guard eq == nil else { throw SessionFailure(.usage, "\(written) takes no value") }
            out.flags.insert(name)
            continue
        }
        throw SessionFailure(.usage, "unknown flag: \(written)",
                             candidates: spec.valued.union(spec.flags).union(spec.aliases.keys).sorted())
    }
    try readKind(spec, into: &out)
    guard out.positional.count <= spec.positional else {
        let extra = out.positional.dropFirst(spec.positional).joined(separator: " ")
        throw SessionFailure(.usage, "unexpected argument: \(extra)" + (spec.extraHint.map { " (\($0))" } ?? ""))
    }
    return out
}

/// Moves the kind from the first positional (or `spec.kindFlag`) to `out.kind`.
private func readKind(_ spec: ArgSpec, into out: inout ParsedArgs) throws(SessionFailure) {
    guard spec.kind != .none else { return }
    let names = spec.kinds.map(\.rawValue)
    let written: String?
    if let flag = spec.kindFlag {
        written = out.values[flag]
    } else {
        written = out.positional.first
        if written != nil { out.positional.removeFirst() }
    }
    guard let written else {
        guard spec.kind == .optional else { throw SessionFailure(.usage, "one <kind> is required", candidates: names) }
        return
    }
    guard let k = BackendKind(rawValue: written), spec.kinds.contains(k) else {
        throw SessionFailure(.usage, "unknown kind: \(written)", candidates: names)
    }
    out.kind = k
}

/// The value of `flag`, which must be one of `allowed`; `fallback` when the flag is absent.
func choice(_ a: ParsedArgs, _ flag: String, _ allowed: [String],
            fallback: String) throws(SessionFailure) -> String {
    let v = a.values[flag] ?? fallback
    guard allowed.contains(v) else {
        throw SessionFailure(.usage, "bad \(flag): \(v)", candidates: allowed)
    }
    return v
}

/// A whole number from `flag`, or `fallback` when the flag is absent.
func intValue(_ a: ParsedArgs, _ flag: String, fallback: Int, unit: String) throws(SessionFailure) -> Int {
    guard let w = a.values[flag] else { return fallback }
    guard let v = Int(w) else { throw SessionFailure(.usage, "bad \(flag): \(w) (\(unit), integer)") }
    return v
}
