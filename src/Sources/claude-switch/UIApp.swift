import AppKit
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSMenuItemValidation {
    var item: NSStatusItem!
    var status = StatusInfo()
    var lastGather: Date?
    var refreshing = false
    var lastResult = ""
    var policies: [BackendKind: ContextPolicy] = [:]
    var loads: [SessionLoad] = []
    var residency: Residency?
    /// oMLX's `claude_code.*_model`, read with each refresh and shown, not stored (decision Q1).
    var omlxTiers: [OMLXTier: String] = [:]
    /// Whether `codex` is on PATH: the Codex copy item is disabled without it (4.6).
    var codexInstalled = false

    // MARK: lifecycle

    func applicationDidFinishLaunching(_ note: Notification) {
        installEditMenu()
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        setIcon(.unknown)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        rebuildMenu()
        logEvent("app.start", ["lang": kLangPublic()])
        refreshAsync()
    }

    /// LSUIElement apps have no menu bar of their own, so Cmd+V/C/X/A/Z in NSAlert text
    /// fields only work when an Edit menu is attached to NSApp.mainMenu.
    private func installEditMenu() {
        let main = NSMenu()
        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)
        NSApp.mainMenu = main
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuildMenu()
        if lastGather == nil || Date().timeIntervalSince(lastGather!) > 15 { refreshAsync() }
    }

    // MARK: refresh

    func refreshAsync() {
        guard !refreshing else { return }
        refreshing = true
        let watch = Store.load().policyFor?.values.contains { $0.watchMenu ?? true } ?? true
        DispatchQueue.global(qos: .userInitiated).async {
            let st = gatherStatus()
            var pols: [BackendKind: ContextPolicy] = [:]
            for k in [BackendKind.strata, .lmstudio, .omlx, .custom] where st.backends.first(where: { $0.kind == k })?.present == true {
                pols[k] = policyFor(k)
            }
            let om = readOMLXSettings()
            var tiers: [OMLXTier: String] = [:]
            tiers[.opus] = om?.opusModel
            tiers[.sonnet] = om?.sonnetModel
            tiers[.haiku] = om?.haikuModel
            let codex = findTool("codex") != nil
            let res = strataResidency()
            let seen = watch ? scanSessions(minutes: 120, limit: 8) : []
            let live = watch ? Watch.live() : []
            var merged = live
            for x in seen where !merged.contains(where: { $0.project == x.project && abs($0.used - x.used) < 4096 }) { merged.append(x) }
            merged.sort { $0.used > $1.used }
            DispatchQueue.main.async {
                self.status = st
                self.policies = pols
                self.residency = res
                self.loads = merged
                self.omlxTiers = tiers
                self.codexInstalled = codex
                self.lastGather = Date()
                self.refreshing = false
                self.setIcon(st.currentKind)
            }
        }
    }

    func backend(_ k: BackendKind) -> Backend? { status.backends.first { $0.kind == k } }

    func describeCurrent() -> String {
        switch status.currentKind {
        case .official:
            return T("menu.official") + ((backend(.official)?.serving ?? true) ? "" : "  ⚠")
        case .console:
            let b = backend(.console)
            let dot = (b?.serving ?? false) ? "●" : "○"
            return "\(T("menu.console")) \(dot) · \(status.currentModel ?? "auto")"
        case .hybrid:
            let b = backend(.hybrid)
            let dot = (b?.serving ?? false) ? "●" : "○"
            return "\(T("menu.hybrid")) \(dot) · \(status.currentModel ?? "auto")"
        case .custom:
            return "custom · " + (status.currentBase ?? "?")
        default:
            let b = backend(status.currentKind)
            let dot = (b?.serving ?? false) ? "●" : "○"
            return "\(b?.title ?? status.currentKind.rawValue) \(dot)" +
                   (status.currentModel.map { " · \($0)" } ?? "")
        }
    }

    // MARK: icon

    func setIcon(_ kind: BackendKind) {
        let sym = NSImage(systemSymbolName: "switch.2",
                          accessibilityDescription: T("app.name"))
            ?? NSImage(systemSymbolName: "arrow.triangle.2.circlepath",
                       accessibilityDescription: T("app.name"))
        sym?.isTemplate = true
        let color: NSColor
        let worst = loads.compactMap { $0.pctBudget }.max() ?? 0
        switch kind {
        case .official: color = .secondaryLabelColor
        case .console:  color = .systemBlue
        case .hybrid:   color = .systemPurple
        case .lmstudio: color = .systemGreen
        case .strata:   color = .systemOrange
        case .omlx:     color = .systemTeal
        default:        color = .systemGray
        }
        let tint: NSColor
        if worst >= 100 { tint = .systemRed }
        else if worst >= 80 { tint = .systemYellow }
        else { tint = color }
        item.button?.image = sym
        item.button?.attributedTitle = NSAttributedString(
            string: " ●",
            attributes: [.foregroundColor: tint, .font: NSFont.systemFont(ofSize: 9)])
    }

    // MARK: menu

    @discardableResult
    func addDisabled(_ menu: NSMenu, _ text: String) -> NSMenuItem {
        let it = NSMenuItem(title: text, action: nil, keyEquivalent: "")
        it.isEnabled = false
        menu.addItem(it)
        return it
    }

    func colored(_ base: String, _ suffix: String) -> NSAttributedString {
        let a = NSMutableAttributedString(string: base)
        a.append(NSAttributedString(string: suffix,
            attributes: [.foregroundColor: NSColor.secondaryLabelColor]))
        return a
    }

    private func buildModelMenu(for kind: BackendKind, backend b: Backend, selected sel: String?, includeAuto: Bool) -> NSMenu {
        let gsub = NSMenu()
        if includeAuto {
            let autoItem = NSMenuItem(title: T("menu.model.default"),
                                      action: #selector(doSwitchWithModel(_:)), keyEquivalent: "")
            autoItem.target = self
            autoItem.representedObject = ["kind": kind.rawValue, "model": "auto"]
            autoItem.state = ((sel ?? "").isEmpty) ? .on : .off
            gsub.addItem(autoItem)
            if !b.models.isEmpty { gsub.addItem(.separator()) }
        }
        if b.models.isEmpty && !includeAuto {
            addDisabled(gsub, T("ui.none"))
            return gsub
        }
        for m in b.models.prefix(24) {
            let ctx = m.ctx.map { " · \(fmtTokens($0))" } ?? ""
            let mi = NSMenuItem(title: m.id + ctx,
                                action: #selector(doSwitchWithModel(_:)), keyEquivalent: "")
            mi.target = self
            mi.representedObject = ["kind": kind.rawValue, "model": m.id]
            mi.state = (sel == m.id) ? .on : .off
            gsub.addItem(mi)
        }
        return gsub
    }

    func rebuildMenu() {
        guard let menu = item.menu else { return }
        menu.removeAllItems()

        // 0. Compact status header
        addDisabled(menu, "Claude API Switch")
        addDisabled(menu, "  " + T("menu.current") + ": " + describeCurrent())
        if !lastResult.isEmpty { addDisabled(menu, "  " + lastResult) }
        if let pct = loads.compactMap({ $0.pctBudget }).max(), pct >= 80 {
            addDisabled(menu, "  " + (pct >= 100 ? "⛔ " : "⚠ ") + T("menu.ctx.sessions")
                        + " " + String(Int(pct)) + "%")
        }
        menu.addItem(.separator())

        let cfg = Store.load()
        let cfgSel = cfg.modelFor
        let hasConsole = backend(.console)?.present == true
        let consoleServing = backend(.console)?.serving == true
        let declared = backend(.custom)?.present == true

        // 1. Official Claude API (direct click)
        let offItem = NSMenuItem(title: T("menu.official"), action: #selector(doSwitch(_:)), keyEquivalent: "")
        offItem.target = self
        offItem.representedObject = BackendKind.official.rawValue
        offItem.state = (status.currentKind == .official) ? .on : .off
        if !(backend(.official)?.serving ?? true) {
            offItem.attributedTitle = colored(T("menu.official"), "  (⚠)")
        }
        menu.addItem(offItem)

        // 2. Console API Credit group (Full session + Hybrid MCP + Models + Keychain setup)
        let conGroup = NSMenuItem(title: T("menu.console"), action: nil, keyEquivalent: "")
        conGroup.state = (status.currentKind == .console || status.currentKind == .hybrid) ? .on : .off
        var conSuffix = ""
        if status.currentKind == .console { conSuffix = "  (전체)" }
        else if status.currentKind == .hybrid { conSuffix = "  (MCP)" }
        else if !hasConsole { conSuffix = "  (\(T("state.nokey")))" }
        else if !consoleServing { conSuffix = "  (\(T("state.down")))" }
        if !conSuffix.isEmpty { conGroup.attributedTitle = colored(T("menu.console"), conSuffix) }

        let conSub = NSMenu()
        let fullItem = NSMenuItem(title: T("menu.console.full"), action: #selector(doSwitch(_:)), keyEquivalent: "")
        fullItem.target = self
        fullItem.representedObject = BackendKind.console.rawValue
        fullItem.state = (status.currentKind == .console) ? .on : .off
        conSub.addItem(fullItem)

        let hybItem = NSMenuItem(title: T("menu.hybrid"), action: #selector(doSwitch(_:)), keyEquivalent: "")
        hybItem.target = self
        hybItem.representedObject = BackendKind.hybrid.rawValue
        hybItem.state = (status.currentKind == .hybrid) ? .on : .off
        conSub.addItem(hybItem)

        if let cb = backend(.console), cb.serving, !cb.models.isEmpty {
            conSub.addItem(.separator())
            let fullMod = NSMenuItem(title: T("menu.console.models.full"), action: nil, keyEquivalent: "")
            fullMod.submenu = buildModelMenu(for: .console, backend: cb, selected: cfgSel?["console"], includeAuto: true)
            conSub.addItem(fullMod)

            let hybMod = NSMenuItem(title: T("menu.console.models.hybrid"), action: nil, keyEquivalent: "")
            hybMod.submenu = buildModelMenu(for: .hybrid, backend: cb, selected: cfgSel?["hybrid"], includeAuto: true)
            conSub.addItem(hybMod)

            let conSess = NSMenuItem(title: T("menu.newsession"), action: nil, keyEquivalent: "")
            let conSessSub = NSMenu()
            for (k, lbl) in [(BackendKind.console, T("menu.console.full")),
                             (BackendKind.hybrid, T("menu.hybrid"))] {
                let mi = NSMenuItem(title: lbl, action: #selector(doCopyCommand(_:)), keyEquivalent: "")
                mi.target = self
                mi.representedObject = k.rawValue
                conSessSub.addItem(mi)
            }
            conSess.submenu = conSessSub
            conSub.addItem(conSess)

            let askItem = NSMenuItem(title: T("menu.console.askcopy"), action: nil, keyEquivalent: "")
            let askSub = NSMenu()
            let recentSessions = listProjectSessions(allProjects: true, includeWorktrees: true, limit: 8)
            for s in recentSessions {
                let proj = (s.cwd as NSString?)?.lastPathComponent ?? s.projectDirName
                let snip = s.lastPrompt.map { " · \($0)" } ?? ""
                let mi = NSMenuItem(title: "", action: #selector(doCopyRawCommand(_:)), keyEquivalent: "")
                mi.target = self
                mi.representedObject = "cc-ask -s \(s.shortId) \"\""
                mi.attributedTitle = colored("\(s.shortId)  [\(proj)]", "  \(formatRelativeAge(s.updatedAt))\(snip)")
                askSub.addItem(mi)
            }
            if !recentSessions.isEmpty {
                let tuiItem = NSMenuItem(title: T("menu.console.ask.tui"), action: nil, keyEquivalent: "")
                let tuiSub = NSMenu()
                for s in recentSessions {
                    let proj = (s.cwd as NSString?)?.lastPathComponent ?? s.projectDirName
                    let mi = NSMenuItem(title: "! cc-ask -s \(s.shortId)  [\(proj)]", action: #selector(doCopyRawCommand(_:)), keyEquivalent: "")
                    mi.target = self
                    mi.representedObject = "! cc-ask -s \(s.shortId) \"\""
                    tuiSub.addItem(mi)
                }
                tuiItem.submenu = tuiSub
                askSub.addItem(.separator())
                askSub.addItem(tuiItem)
                askSub.addItem(.separator())
            }
            let oneShotMi = NSMenuItem(title: T("menu.console.ask.oneshot"), action: #selector(doCopyRawCommand(_:)), keyEquivalent: "")
            oneShotMi.target = self
            oneShotMi.representedObject = "cc-ask \"\""
            askSub.addItem(oneShotMi)
            let listMi = NSMenuItem(title: T("menu.console.ask.list"), action: #selector(doCopyRawCommand(_:)), keyEquivalent: "")
            listMi.target = self
            listMi.representedObject = "cc-ask -l"
            askSub.addItem(listMi)
            askItem.submenu = askSub
            conSub.addItem(askItem)
        }

        conSub.addItem(.separator())
        let setCon = NSMenuItem(title: T("menu.console.set"), action: #selector(doSetConsoleKey), keyEquivalent: "")
        setCon.target = self
        if let masked = backend(.console)?.token.map({ maskSecret($0) }), !masked.isEmpty {
            setCon.attributedTitle = colored(T("menu.console.set"), "  (\(masked))")
        }
        conSub.addItem(setCon)
        if hasConsole {
            let clrCon = NSMenuItem(title: T("menu.console.clear"), action: #selector(doClearConsoleKey), keyEquivalent: "")
            clrCon.target = self
            conSub.addItem(clrCon)
        }
        conGroup.submenu = conSub
        menu.addItem(conGroup)

        // 3. Local Engines group (LM Studio + Strata + Models + Server + Context policy)
        let locGroup = NSMenuItem(title: T("menu.local.group"), action: nil, keyEquivalent: "")
        let isLocalActive = [BackendKind.lmstudio, .strata, .omlx].contains(status.currentKind)
        locGroup.state = isLocalActive ? .on : .off
        let lmServing = backend(.lmstudio)?.serving ?? false
        let strServing = backend(.strata)?.serving ?? false
        let omlxServing = backend(.omlx)?.serving ?? false
        var locSuffix = ""
        if status.currentKind == .lmstudio { locSuffix = "  (LM Studio)" }
        else if status.currentKind == .strata { locSuffix = "  (Strata)" }
        else if status.currentKind == .omlx { locSuffix = "  (oMLX)" }
        else if lmServing || strServing || omlxServing { locSuffix = "  (\(T("state.serving")))" }
        if !locSuffix.isEmpty { locGroup.attributedTitle = colored(T("menu.local.group"), locSuffix) }

        let locSub = NSMenu()
        for kind in [BackendKind.lmstudio, .strata] {
            let key = (kind == .lmstudio) ? "menu.lmstudio" : "menu.strata"
            let it = NSMenuItem(title: T(key), action: #selector(doSwitch(_:)), keyEquivalent: "")
            it.target = self
            it.representedObject = kind.rawValue
            it.state = (status.currentKind == kind) ? .on : .off
            let sv = backend(kind)?.serving ?? false
            it.attributedTitle = colored(T(key), "  (\(sv ? T("state.serving") : T("state.down")))")
            locSub.addItem(it)
        }
        if backend(.omlx)?.present == true { addOMLXItems(locSub) }
        locSub.addItem(.separator())

        // Local models submenu
        let locModelsItem = NSMenuItem(title: T("menu.models"), action: nil, keyEquivalent: "")
        let locModelsSub = NSMenu()
        var anyLocModels = false
        for kind in [BackendKind.lmstudio, .strata] {
            guard let b = backend(kind), !b.models.isEmpty else { continue }
            anyLocModels = true
            let g = NSMenuItem(title: b.title, action: nil, keyEquivalent: "")
            g.submenu = buildModelMenu(for: kind, backend: b, selected: cfgSel?[kind.rawValue] ?? b.model, includeAuto: false)
            locModelsSub.addItem(g)
        }
        if !anyLocModels { addDisabled(locModelsSub, T("ui.none")) }
        locModelsItem.submenu = locModelsSub
        locSub.addItem(locModelsItem)

        // Local server control submenu
        let serverItem = NSMenuItem(title: T("menu.server"), action: nil, keyEquivalent: "")
        let serverSub = NSMenu()
        let lmToggle = NSMenuItem(title: lmServing ? T("menu.lm.stop") : T("menu.lm.start"),
                                  action: #selector(doLMToggle), keyEquivalent: "")
        lmToggle.target = self
        serverSub.addItem(lmToggle)
        let strataLaunch = NSMenuItem(title: T("menu.strata.launch"),
                                      action: #selector(doStrataLaunch), keyEquivalent: "")
        strataLaunch.target = self
        serverSub.addItem(strataLaunch)
        serverItem.submenu = serverSub
        locSub.addItem(serverItem)

        // Local context / compaction policy submenu
        let ctxItem = NSMenuItem(title: T("menu.context"), action: nil, keyEquivalent: "")
        let ctxSub = NSMenu()
        for kind in [BackendKind.strata, .lmstudio, .omlx, .custom] {
            guard let p = policies[kind] else { continue }
            addDisabled(ctxSub, kindTitle(kind))
            addDisabled(ctxSub, "  " + policyLine(p) + "  (" + p.windowReason + ")")
            for w in p.warnings.prefix(3) {
                addDisabled(ctxSub, "  " + (w.level == .danger ? "⛔ " : "⚠ ") + w.text)
            }
        }
        ctxSub.addItem(.separator())
        let ov = cfg.policyFor ?? [:]
        for (key, sel, action) in [
            ("menu.ctx.statusline", (ov[statusKind.rawValue]?.statusLine ?? true), #selector(doToggleStatusline)),
            ("menu.ctx.watch", (ov[statusKind.rawValue]?.watchMenu ?? true), #selector(doToggleWatch)),
            ("menu.ctx.autowin", !(ov[statusKind.rawValue]?.autoWindow ?? false), #selector(doToggleAutoWindow))] {
            let mi = NSMenuItem(title: T(key), action: action, keyEquivalent: "")
            mi.target = self
            mi.representedObject = statusKind.rawValue
            mi.state = sel ? .on : .off
            ctxSub.addItem(mi)
        }
        let rewrite = NSMenuItem(title: T("menu.ctx.rebuild"),
                                 action: #selector(doRewriteProfiles), keyEquivalent: "")
        rewrite.target = self
        ctxSub.addItem(rewrite)
        ctxItem.submenu = ctxSub
        locSub.addItem(ctxItem)

        // Local new-session command submenu
        let locSess = NSMenuItem(title: T("menu.newsession"), action: nil, keyEquivalent: "")
        let locSessSub = NSMenu()
        for kind in [BackendKind.lmstudio, .strata] {
            let mi = NSMenuItem(title: backend(kind)?.title ?? kind.rawValue,
                                action: #selector(doCopyCommand(_:)), keyEquivalent: "")
            mi.target = self
            mi.representedObject = kind.rawValue
            locSessSub.addItem(mi)
        }
        locSess.submenu = locSessSub
        locSub.addItem(locSess)

        locGroup.submenu = locSub
        menu.addItem(locGroup)

        // 4. Custom Endpoint group
        let cusGroup = NSMenuItem(title: T("menu.custom"), action: nil, keyEquivalent: "")
        cusGroup.state = (status.currentKind == .custom) ? .on : .off
        if let cb = backend(.custom), cb.present {
            let stTxt = cb.serving ? cb.title : T("state.down")
            cusGroup.attributedTitle = colored(T("menu.custom"), "  (\(stTxt))")
        }
        let cusSub = NSMenu()
        if let cb = backend(.custom), cb.present {
            let sw = NSMenuItem(title: "\(T("menu.custom.switch")) \(cb.title)",
                                action: #selector(doSwitch(_:)), keyEquivalent: "")
            sw.target = self
            sw.representedObject = BackendKind.custom.rawValue
            sw.state = (status.currentKind == .custom) ? .on : .off
            if !cb.serving { sw.attributedTitle = colored("\(T("menu.custom.switch")) \(cb.title)", "  (\(T("state.down")))") }
            cusSub.addItem(sw)

            if !cb.models.isEmpty {
                let cm = NSMenuItem(title: T("menu.models"), action: nil, keyEquivalent: "")
                cm.submenu = buildModelMenu(for: .custom, backend: cb, selected: cfgSel?["custom"] ?? cb.model, includeAuto: false)
                cusSub.addItem(cm)
            }
            let cp = NSMenuItem(title: T("menu.newsession"), action: #selector(doCopyCommand(_:)), keyEquivalent: "")
            cp.target = self
            cp.representedObject = BackendKind.custom.rawValue
            cusSub.addItem(cp)
            cusSub.addItem(.separator())
        }
        let setEp = NSMenuItem(title: T("menu.custom.set"), action: #selector(doSetEndpoint), keyEquivalent: "")
        setEp.target = self
        cusSub.addItem(setEp)
        if declared {
            let clr = NSMenuItem(title: T("menu.custom.clear"), action: #selector(doClearEndpoint), keyEquivalent: "")
            clr.target = self
            cusSub.addItem(clr)
        }
        cusGroup.submenu = cusSub
        menu.addItem(cusGroup)

        menu.addItem(.separator())

        // 5. Refresh + Tools & History group
        let refresh = NSMenuItem(title: T("menu.refresh"), action: #selector(doRefresh), keyEquivalent: "r")
        refresh.target = self
        menu.addItem(refresh)

        let toolsGroup = NSMenuItem(title: T("menu.tools.group"), action: nil, keyEquivalent: "")
        let toolsSub = NSMenu()
        if !loads.isEmpty {
            addDisabled(toolsSub, T("menu.ctx.sessions"))
            for l in loads.prefix(5) {
                let pct = l.pctBudget.map { String(Int($0)) + "%" } ?? (l.pctWindow.map { String(Int($0)) + "%" } ?? "?")
                let flag = (l.pctBudget.map { $0 >= 100 ? " ⛔" : ($0 >= 80 ? " ⚠" : "") } ?? "")
                let cost = (l.costUsd.flatMap { $0 > 0 ? String(format: " · $%.2f", $0) : nil }) ?? ""
                addDisabled(toolsSub, "  " + l.project + "  " + fmtTokens(l.used) + " " + pct + cost + flag)
            }
            toolsSub.addItem(.separator())
        }
        let restoreItem = NSMenuItem(title: T("menu.restore"), action: nil, keyEquivalent: "")
        let restoreSub = NSMenu()
        let backups = SettingsEditor().listBackups()
        if backups.isEmpty {
            addDisabled(restoreSub, T("ui.none"))
        } else {
            for f in backups.prefix(10) {
                let mi = NSMenuItem(title: f, action: #selector(doRestore(_:)), keyEquivalent: "")
                mi.target = self
                mi.representedObject = Paths.backups + "/" + f
                restoreSub.addItem(mi)
            }
        }
        restoreItem.submenu = restoreSub
        toolsSub.addItem(restoreItem)

        let openSet = NSMenuItem(title: T("menu.open.settings"), action: #selector(doOpenSettings), keyEquivalent: "")
        openSet.target = self
        toolsSub.addItem(openSet)
        let openLog = NSMenuItem(title: T("menu.open.log"), action: #selector(doOpenLog), keyEquivalent: "")
        openLog.target = self
        toolsSub.addItem(openLog)
        let instCli = NSMenuItem(title: T("menu.install.cli"), action: #selector(doInstallCLI), keyEquivalent: "")
        instCli.target = self
        toolsSub.addItem(instCli)
        toolsSub.addItem(.separator())
        addDisabled(toolsSub, T("state.newsession"))
        toolsGroup.submenu = toolsSub
        menu.addItem(toolsGroup)

        menu.addItem(.separator())

        // 6. Autostart & Quit
        let auto = NSMenuItem(title: T("menu.autostart"), action: #selector(doToggleAutostart), keyEquivalent: "")
        auto.target = self
        auto.state = autostartEnabled() ? .on : .off
        menu.addItem(auto)

        let quit = NSMenuItem(title: T("menu.quit"), action: #selector(doQuit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
    }

    /// oMLX in "Local Engines" (docs/04 4.6): the switch line with its state, the tier models
    /// oMLX's settings.json names (shown, not editable), discovery's notes, and the two copy
    /// items, whose enabled state `validateMenuItem` decides.
    private func addOMLXItems(_ sub: NSMenu) {
        let it = NSMenuItem(title: T("menu.omlx"), action: #selector(doSwitch(_:)), keyEquivalent: "")
        it.target = self
        it.representedObject = BackendKind.omlx.rawValue
        it.state = (status.currentKind == .omlx) ? .on : .off
        let sv = backend(.omlx)?.serving ?? false
        it.attributedTitle = colored(T("menu.omlx"), "  (\(sv ? T("state.serving") : T("state.down")))")
        sub.addItem(it)
        for (tier, label) in [(OMLXTier.opus, "Opus"), (.sonnet, "Sonnet"), (.haiku, "Haiku")] {
            let model = omlxTiers[tier].flatMap { $0.isEmpty ? nil : $0 } ?? T("ui.none")
            addDisabled(sub, "    \(label) · \(model)")
        }
        for n in backend(.omlx)?.notes ?? [] { addDisabled(sub, "    ⚠ " + n) }
        for (tool, key) in [(SessionTool.claude, "menu.omlx.copy.claude"), (.codex, "menu.omlx.copy.codex")] {
            let mi = NSMenuItem(title: "    " + T(key), action: #selector(doCopySessionCommand(_:)), keyEquivalent: "")
            mi.target = self
            mi.representedObject = ["kind": BackendKind.omlx.rawValue, "tool": tool.rawValue]
            if tool == .codex && !codexInstalled { mi.toolTip = T("menu.omlx.codex.missing") }
            sub.addItem(mi)
        }
    }

    /// The copy items of 4.6 are enabled while their backend is serving, and the Codex one
    /// also needs `codex` on PATH. Every other item keeps AppKit's default (enabled).
    func validateMenuItem(_ mi: NSMenuItem) -> Bool {
        guard mi.action == #selector(doCopySessionCommand(_:)) else { return true }
        guard let d = mi.representedObject as? [String: String],
              let kind = BackendKind(rawValue: d["kind"] ?? ""),
              backend(kind)?.serving == true else { return false }
        return d["tool"] != SessionTool.codex.rawValue || codexInstalled
    }

    // MARK: actions

    func runWork(_ work: @escaping () -> SwitchResult) {
        let sym = NSImage(systemSymbolName: "hourglass", accessibilityDescription: nil)
        sym?.isTemplate = true
        item.button?.image = sym
        DispatchQueue.global(qos: .userInitiated).async {
            let r = work()
            DispatchQueue.main.async {
                self.lastResult = (r.ok ? "✓ " : "✗ ") + r.message
                if !r.ok { NSSound.beep() }
                logEvent("ui.result", ["ok": r.ok, "message": r.message])
                self.refreshing = false
                self.refreshAsync()
            }
        }
    }

    @objc func doSwitch(_ s: NSMenuItem) {
        guard let k = s.representedObject as? String, let kind = BackendKind(rawValue: k) else { return }
        if (kind == .console || kind == .hybrid) && readConsoleKey() == nil {
            guard promptAndStoreConsoleKey() else { return }
        }
        runWork { switchTo(kind) }
    }

    @objc func doSwitchWithModel(_ s: NSMenuItem) {
        guard let d = s.representedObject as? [String: String],
              let k = d["kind"], let kind = BackendKind(rawValue: k),
              let model = d["model"] else { return }
        runWork { switchTo(kind, model: model) }
    }

    @objc func doLMToggle() {
        let serving = backend(.lmstudio)?.serving ?? false
        runWork {
            if serving {
                stopLMStudioServer()
                return SwitchResult(ok: true, message: "LM Studio server stopped")
            } else {
                let ok = startLMStudioServer()
                return SwitchResult(ok: ok, message: ok ? "LM Studio server started"
                                                        : T("note.lm.startfail"))
            }
        }
    }

    @objc func doStrataLaunch() {
        runWork {
            guard launchStrataApp() else {
                return SwitchResult(ok: false, message: "Strata.app not found")
            }
            if let b = waitForStrataServing(timeout: 40) {
                return SwitchResult(ok: true, message: "Strata serving at \(b.base ?? "")")
            }
            return SwitchResult(ok: false, message: T("note.strata.down"))
        }
    }


    /// Which backend's overrides the toggles edit: the current one if it is one of
    /// ours, otherwise Strata.
    var statusKind: BackendKind {
        switch status.currentKind {
        case .lmstudio: return .lmstudio
        case .custom:   return .custom
        case .omlx:     return .omlx
        default:        return .strata
        }
    }

    // MARK: declared endpoint

    private func alertSymbolIcon(_ name: String) -> NSImage? {
        let cfg = NSImage.SymbolConfiguration(pointSize: 30, weight: .medium)
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(cfg)
    }

    /// Fixed-coordinate container with top clearance so NSAlert's informativeText never overlaps
    /// the top field or caption on macOS Sequoia/Tahoe.
    private func endpointFields(_ c: CustomEndpoint?)
        -> (NSView, NSTextField, NSSecureTextField, NSTextField) {
        let w: CGFloat = 260
        let box = NSView(frame: NSRect(x: 0, y: 0, width: w, height: 126))
        let baseF = NSTextField(frame: NSRect(x: 0, y: 94, width: w, height: 24))
        baseF.placeholderString = "http://127.0.0.1:8080"
        baseF.stringValue = c?.base ?? ""

        let tokCap = NSTextField(labelWithString: T("dialog.token"))
        tokCap.textColor = .secondaryLabelColor
        tokCap.frame = NSRect(x: 0, y: 74, width: w, height: 16)
        let tokenF = NSSecureTextField(frame: NSRect(x: 0, y: 48, width: w, height: 24))
        tokenF.stringValue = c?.token ?? ""

        let modCap = NSTextField(labelWithString: T("dialog.model"))
        modCap.textColor = .secondaryLabelColor
        modCap.frame = NSRect(x: 0, y: 28, width: w, height: 16)
        let modelF = NSTextField(frame: NSRect(x: 0, y: 2, width: w, height: 24))
        modelF.placeholderString = "model id"
        modelF.stringValue = c?.model ?? ""

        for v in [baseF as NSView, tokCap, tokenF, modCap, modelF] { box.addSubview(v) }
        return (box, baseF, tokenF, modelF)
    }

    @objc func doSetEndpoint(_ s: NSMenuItem) {
        let (box, baseF, tokenF, modelF) = endpointFields(Store.load().custom)
        let alert = NSAlert()
        if let ic = alertSymbolIcon("network") { alert.icon = ic }
        alert.messageText = T("menu.custom")
        alert.informativeText = T("dialog.base")
        alert.addButton(withTitle: T("ui.ok"))
        alert.addButton(withTitle: T("ui.cancel"))
        alert.accessoryView = box
        alert.window.initialFirstResponder = baseF
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { rebuildMenu(); return }
        var base = baseF.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/v1") { base = String(base.dropLast(3)) }
        guard !base.isEmpty else {
            lastResult = "✗ " + T("dialog.base")
            rebuildMenu()
            return
        }
        var cfg = Store.load()
        cfg.custom = CustomEndpoint(
            title: nil, base: base,
            token: tokenF.stringValue.isEmpty ? nil : tokenF.stringValue,
            model: modelF.stringValue.isEmpty ? nil : modelF.stringValue)
        Store.save(cfg)
        logEvent("custom.set", ["base": base, "token": tokenF.stringValue,
                                "model": modelF.stringValue])
        lastResult = "✓ " + T("menu.custom") + ": " + base
        lastGather = nil
        refreshAsync()
        rebuildMenu()
    }

    @objc func doClearEndpoint(_ s: NSMenuItem) {
        var cfg = Store.load()
        cfg.custom = nil
        Store.save(cfg)
        logEvent("custom.clear")
        lastResult = "✓ " + T("menu.custom.clear")
        lastGather = nil
        refreshAsync()
        rebuildMenu()
    }

    @discardableResult
    func promptAndStoreConsoleKey() -> Bool {
        let w: CGFloat = 260
        let box = NSView(frame: NSRect(x: 0, y: 0, width: w, height: 80))
        let existing = readConsoleKey()
        let keyF = NSSecureTextField(frame: NSRect(x: 0, y: 48, width: w, height: 24))
        keyF.placeholderString = existing.map { maskSecret($0) } ?? "sk-ant-api03-…"
        let modCap = NSTextField(labelWithString: T("dialog.model"))
        modCap.textColor = .secondaryLabelColor
        modCap.frame = NSRect(x: 0, y: 28, width: w, height: 16)
        let modF = NSTextField(frame: NSRect(x: 0, y: 2, width: w, height: 24))
        modF.placeholderString = "auto"
        modF.stringValue = Store.load().modelFor?["console"] ?? ""
        for v in [keyF as NSView, modCap, modF] { box.addSubview(v) }

        let alert = NSAlert()
        if let ic = alertSymbolIcon("key.horizontal.fill") { alert.icon = ic }
        alert.messageText = T("menu.console")
        alert.informativeText = T("dialog.console.info")
        alert.addButton(withTitle: T("ui.ok"))
        alert.addButton(withTitle: T("ui.cancel"))
        alert.accessoryView = box
        alert.window.initialFirstResponder = keyF
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { rebuildMenu(); return false }

        let typedKey = keyF.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if !typedKey.isEmpty {
            guard writeConsoleKey(typedKey) else {
                lastResult = "✗ Keychain write failed"
                rebuildMenu()
                return false
            }
            invalidateConsoleCache()
        } else if existing == nil {
            lastResult = "✗ " + T("note.console.nokey")
            rebuildMenu()
            return false
        }
        let m = modF.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if m.isEmpty || m == "auto" || m == "default" {
            Store.setModel(kind: "console", model: nil)
        } else {
            Store.setModel(kind: "console", model: m)
        }
        logEvent("console.set", ["key": typedKey.isEmpty ? (existing ?? "") : typedKey, "model": m])
        return true
    }

    @objc func doSetConsoleKey(_ s: NSMenuItem) {
        guard promptAndStoreConsoleKey() else { return }
        lastResult = "✓ " + T("menu.console")
        lastGather = nil
        refreshAsync()
        rebuildMenu()
    }

    @objc func doClearConsoleKey(_ s: NSMenuItem) {
        if status.currentKind == .console || status.currentKind == .hybrid {
            _ = switchTo(.official)
        }
        _ = deleteConsoleKey()
        Store.setModel(kind: "console", model: nil)
        Store.setModel(kind: "hybrid", model: nil)
        invalidateConsoleCache()
        logEvent("console.clear")
        lastResult = "✓ " + T("menu.console.clear")
        lastGather = nil
        refreshAsync()
        rebuildMenu()
    }

    @objc func doToggleStatusline(_ s: NSMenuItem) {
        guard let k = s.representedObject as? String, let kind = BackendKind(rawValue: k) else { return }
        var ov = Store.policy(kind)
        ov.statusLine = !(ov.statusLine ?? true)
        Store.setPolicy(kind, ov)
        lastResult = "✓ " + T("menu.ctx.statusline") + ": " + ((ov.statusLine ?? true) ? "on" : "off")
        logEvent("policy.statusline", ["kind": k, "on": ov.statusLine ?? true])
        rebuildMenu()
    }

    @objc func doToggleWatch(_ s: NSMenuItem) {
        guard let k = s.representedObject as? String, let kind = BackendKind(rawValue: k) else { return }
        var ov = Store.policy(kind)
        ov.watchMenu = !(ov.watchMenu ?? true)
        Store.setPolicy(kind, ov)
        lastResult = "✓ " + T("menu.ctx.watch") + ": " + ((ov.watchMenu ?? true) ? "on" : "off")
        logEvent("policy.watch", ["kind": k, "on": ov.watchMenu ?? true])
        rebuildMenu()
    }

    @objc func doToggleAutoWindow(_ s: NSMenuItem) {
        guard let k = s.representedObject as? String, let kind = BackendKind(rawValue: k) else { return }
        var ov = Store.policy(kind)
        ov.autoWindow = !(ov.autoWindow ?? false)
        Store.setPolicy(kind, ov)
        lastResult = "✓ " + T("menu.ctx.autowin") + ": " + ((ov.autoWindow ?? false) ? "off (window published)" : "on (warn only)")
        logEvent("policy.autowindow", ["kind": k, "auto_only": ov.autoWindow ?? false])
        rebuildMenu()
    }

    @objc func doRewriteProfiles() {
        runWork {
            var lines: [String] = []
            var any = false
            for kind in [BackendKind.console, .hybrid, .strata, .lmstudio, .omlx, .custom] {
                if let p = writeProfileFile(kind: kind, model: nil) {
                    any = true
                    lines.append("\(kind.rawValue): \(p.path)")
                    lines.append(policyLine(p.policy))
                }
            }
            if !any { return SwitchResult(ok: false, message: T("switch.fail")) }
            return SwitchResult(ok: true, message: lines.joined(separator: " · "))
        }
    }

    @objc func doRefresh() {
        invalidateConsoleCache()
        lastGather = nil
        refreshing = false
        refreshAsync()
    }

    @objc func doCopyCommand(_ s: NSMenuItem) {
        guard let k = s.representedObject as? String, let kind = BackendKind(rawValue: k) else { return }
        runWork {
            guard let p = writeProfileFile(kind: kind, model: nil) else {
                return SwitchResult(ok: false, message: "\(kind.rawValue): not serving")
            }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(p.command, forType: .string)
            return SwitchResult(ok: true, message: T("ui.clipboard") + " " + p.command)
        }
    }

    /// The `shell` line of `local command <kind> --tool <tool>`, made when the item is chosen:
    /// it writes the session profile and asks the backend, so opening the menu does not.
    /// A failure leaves the clipboard as it was and shows as the result line.
    @objc func doCopySessionCommand(_ s: NSMenuItem) {
        guard let d = s.representedObject as? [String: String],
              let kind = BackendKind(rawValue: d["kind"] ?? ""),
              let tool = SessionTool(rawValue: d["tool"] ?? "") else { return }
        runWork {
            do throws(SessionFailure) {
                let line = try localCommandShell(kind: kind, tool: tool)
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(line, forType: .string)
                return SwitchResult(ok: true, message: T("ui.clipboard") + " " + line)
            } catch let e {
                return SwitchResult(ok: false, message: "\(kind.rawValue) \(tool.rawValue): \(e.message)")
            }
        }
    }

    @objc func doCopyRawCommand(_ s: NSMenuItem) {
        guard let cmd = s.representedObject as? String else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(cmd, forType: .string)
        lastResult = "✓ " + T("ui.clipboard") + " " + cmd
        rebuildMenu()
    }

    @objc func doInstallCLI() {
        let res = installCLIShortcuts()
        if res.ok {
            lastResult = "✓ CLI: " + res.paths.map { ($0 as NSString).lastPathComponent }.joined(separator: ", ")
        } else {
            lastResult = "✗ " + (res.error ?? "CLI install failed")
        }
        rebuildMenu()
    }

    @objc func doRestore(_ s: NSMenuItem) {
        guard let file = s.representedObject as? String else { return }
        runWork {
            do {
                _ = try SettingsEditor().restore(backupFile: file)
                return SwitchResult(ok: true,
                    message: T("ui.restored") + " " + (file as NSString).lastPathComponent)
            } catch let e as SettingsFailure {
                return SwitchResult(ok: false, message: e.message)
            } catch {
                return SwitchResult(ok: false, message: "\(error)")
            }
        }
    }

    @objc func doOpenSettings() {
        _ = runProcess("/usr/bin/open", ["-t", Paths.settings], timeout: 5)
    }

    @objc func doOpenLog() {
        ensureDir(Paths.appSupport)
        _ = runProcess("/usr/bin/open", [Paths.appSupport], timeout: 5)
    }

    @objc func doToggleAutostart() {
        guard Bundle.main.bundleURL.pathExtension == "app" else {
            lastResult = "⚠ " + T("menu.autostart") + ": " + T("ui.autostart.bundleOnly")
            return
        }
        do {
            if autostartEnabled() {
                try SMAppService.mainApp.unregister()
                lastResult = "✓ " + T("menu.autostart") + ": off"
            } else {
                try SMAppService.mainApp.register()
                lastResult = "✓ " + T("menu.autostart") + ": on"
            }
            logEvent("autostart", ["enabled": autostartEnabled()])
            rebuildMenu()
        } catch {
            lastResult = "✗ autostart: \(error.localizedDescription)"
            rebuildMenu()
        }
    }

    func autostartEnabled() -> Bool {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return false }
        return SMAppService.mainApp.status == .enabled
    }

    @objc func doQuit() { NSApp.terminate(nil) }
}

func kLangPublic() -> String {
    return (Locale.current as NSLocale).object(forKey: .languageCode) as? String ?? "en"
}
