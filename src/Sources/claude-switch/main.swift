import AppKit

let cliArgs = Array(CommandLine.arguments.dropFirst())
// Tokens an earlier version kept in config.json go to the Keychain before anything reads them.
let tokenMigrationFailure = Store.migrateTokens()

if cliArgs.isEmpty {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    delegate.lastResult = tokenMigrationFailure.map { "✗ " + $0 } ?? ""
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
} else {
    if let failure = tokenMigrationFailure {
        FileHandle.standardError.write(Data(("claude-switch: " + failure + "\n").utf8))
    }
    exit(cliMain(cliArgs))
}
