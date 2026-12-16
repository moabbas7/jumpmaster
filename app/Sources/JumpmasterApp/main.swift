import AppKit
import Carbon
import Combine
import JumpmasterClient
import JumpmasterCore
import SwiftUI

// Jumpmaster: menu-bar app. The Drop lives on screen; this shell is the quiet
// utility around it (popover, onboarding, settings, history).
//
//   Jumpmaster.app                      normal launch
//   JumpmasterApp --shot popover|onboarding|settings|history [--theme light|dark] [--frame-file PATH]
//                                     render one window with sample data for screenshots
//                                     (no brain connection, no microphone, no prompts)
//   Jumpmaster --self-test DIR          onboarding to the Demo model and a dry run with the
//                                     app's own brain, settings isolated (see SelfTest.swift)
//   JumpmasterApp --render-onboarding DIR
//                                     every onboarding screen to PNG (ImageRenderer, light
//                                     and dark); needs no visible screen

/// An accessory app shows no menu bar, but AppKit still finds the editing shortcuts
/// (Cmd+V, Cmd+C, Cmd+A, Cmd+Z) through the main menu's key equivalents. Without one,
/// nothing sends them to the focused field, so a key could not be pasted.
/// EditMenuTests keeps every one of these items in place.
enum MainMenu {
    /// Title, selector name and key of each editing command, in menu order.
    static let editing: [(title: String, action: String, key: String)] = [
        ("Undo", "undo:", "z"), ("Redo", "redo:", "Z"),
        ("Cut", "cut:", "x"), ("Copy", "copy:", "c"), ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a"),
    ]

    static func build(updateItem: NSMenuItem) -> NSMenu {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(updateItem)
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Jumpmaster", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)
        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        for (i, e) in editing.enumerated() {
            if i == 2 { edit.addItem(.separator()) }
            // No target: the command goes to the first responder (the focused field).
            edit.addItem(withTitle: e.title, action: Selector(e.action), keyEquivalent: e.key)
        }
        editItem.submenu = edit
        main.addItem(editItem)
        return main
    }

    static func install(updateItem: NSMenuItem) {
        NSApp.mainMenu = build(updateItem: updateItem)
    }
}

enum DockPresence {
    static func policy(showInDock: Bool) -> NSApplication.ActivationPolicy { showInDock ? .regular : .accessory }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    let state = AppState.shared
    var statusItem: NSStatusItem?
    let popover = NSPopover()
    var windows: [String: NSWindow] = [:]
    var hotkey: Hotkey?
    var stopHotkey: Hotkey?
    /// Esc as a global hot key, held only while a task or Live is running
    /// and only when the input tap cannot hear the keyboard (no Input
    /// Monitoring). It needs no permission, so Esc twice always works.
    var escHotkey: Hotkey?
    private var escObserver: AnyCancellable?
    var openHotkey: Hotkey?
    /// The command box as a floating window, when the menu-bar icon cannot hold the popover.
    var commandPanel: NSPanel?
    private var indicatorObserver: AnyCancellable?
    /// Built-in updates (design: src/jumpmaster/update.py): nothing is asked until the user clicks
    /// "Check for Updates…" or turns on the daily check.
    var updates: UpdateController?
    let updateItem = NSMenuItem(title: "Check for Updates…", action: nil, keyEquivalent: "")

    func installMenu() {
        updateItem.target = updates
        updateItem.action = #selector(UpdateController.menuAction)
        MainMenu.install(updateItem: updateItem)
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        let u = UpdateController(state: state)
        u.changed = { [weak self] in self?.refreshUpdateItem() }
        state.openUpdate = { [weak self, weak u] in
            self?.popover.performClose(nil)
            u?.menuAction()
        }
        updates = u
        installMenu()
        u.start()
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = StatusIcon.image(running: false)
        item.button?.target = self
        item.button?.action = #selector(togglePopover)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        item.button?.setAccessibilityLabel("Jumpmaster")
        statusItem = item

        popover.behavior = .transient
        popover.delegate = self
        popover.contentViewController = NSHostingController(rootView: PopoverView(
            state: state, openSettings: { [weak self] in self?.show("settings") }, openHistory: { [weak self] in self?.show("history") }))

        state.overlay.model.visible = state.showBuddy
        state.overlay.model.followPointer = state.followCursor
        state.overlay.show()
        state.armEscStop = { [weak self] in self?.armEscStop() ?? false }
        escObserver = state.$tasks.map { $0.contains { $0.state == "active" } }.combineLatest(state.$live)
            .map { $0 || $1 }.removeDuplicates()
            .sink { [weak self] running in
                if running { _ = self?.armEscStop() } else { self?.escHotkey = nil }
            }
        indicatorObserver = state.$status.combineLatest(state.$live, state.$captureMode, state.$privateApp)
            .combineLatest(state.$label, state.$listening)
            .sink { [weak self] _ in
                // Published emits before the properties are set.
                DispatchQueue.main.async { self?.refreshIndicator() }
            }
        state.showDisclosure = { [weak self] in
            guard let self, self.windows["onboarding"]?.isVisible != true else { return }
            self.show("disclosure")
        }

        state.runOnboarding = { [weak self] in self?.rerunOnboarding() }
        state.shortcutsChanged = { [weak self] in self?.registerShortcuts() }
        state.dockChanged = { [weak self] in self?.applyDockSetting() }
        applyDockSetting()
        registerShortcuts()
        // Look for a signed-in Codex CLI up front, so a user on the Demo model
        // or without a key is offered the ChatGPT plan without opening Settings.
        if state.modelOffer != nil { state.checkChatGPTPlan() }
        if !state.onboarded { show("onboarding") } else { state.connect() }
    }

    /// Settings > General > Run onboarding again: a fresh flow from the welcome.
    /// The consent already given stays; the disclosure page asks again only for a new company.
    func rerunOnboarding() {
        windows["settings"]?.close()
        windows["onboarding"]?.close()
        windows["onboarding"] = nil
        show("onboarding")
    }

    /// Opening Jumpmaster again (Dock, Finder, Spotlight) opens the command box,
    /// so it is reachable even when the menu-bar icon hides behind the notch.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        sessionEntry()
        return false
    }

    /// The Dock icon and the open shortcut: start a session, or stop the running task.
    func sessionEntry() {
        switch SessionEntry.action(onboarded: state.onboarded, taskRunning: state.current != nil) {
        case .onboarding: show("onboarding")
        case .stop: state.stop()
        case .open: openCommandBox()
        }
    }

    /// Settings > Startup > Show in Dock. Info.plist starts the app as a
    /// menu-bar-only app; a regular app also has a Dock icon and a menu bar.
    func applyDockSetting() {
        let want = DockPresence.policy(showInDock: state.showInDock)
        guard NSApp.activationPolicy() != want else { return }
        NSApp.setActivationPolicy(want)
        // Changing the policy drops key status: keep the window being used in front.
        if windows.values.contains(where: \.isVisible) { NSApp.activate(ignoringOtherApps: true) }
    }

    /// The command box: the popover under the menu-bar icon when the icon is
    /// on screen and clear of the notch, else a floating window (CommandBox).
    func openCommandBox() {
        NSApp.activate(ignoringOtherApps: true)
        if commandBoxPresentation == .popover, let b = statusItem?.button {
            commandPanel?.close()
            if !popover.isShown { showPopover(under: b) }
            return
        }
        showCommandPanel()
    }

    /// macOS acts on this shortcut itself: an input-source shortcut
    /// (symbolic hotkeys 60 and 61) with more than one keyboard input source.
    func systemHolds(_ s: Shortcut) -> Bool {
        SystemShortcuts.holds(s, symbolicHotKeys: AppState.symbolicHotKeys, keyboardSources: AppState.keyboardSources)
    }

    var commandBoxPresentation: CommandBox.Presentation {
        guard let b = statusItem?.button, let w = b.window else { return .floating }
        let frame = w.convertToScreen(b.convert(b.bounds, to: nil))
        let screen = w.screen
        let notch = screen.flatMap { CommandBox.notch(leftArea: $0.auxiliaryTopLeftArea, rightArea: $0.auxiliaryTopRightArea) }
        return CommandBox.presentation(button: frame, visible: w.occlusionState.contains(.visible),
                                       screen: screen?.frame, notch: notch)
    }

    /// Show the popover under the icon, then check where AppKit really put
    /// it. In a full-screen Space with the menu bar hidden the icon is not on
    /// screen and the popover lands in a corner: then the floating window is
    /// used instead, so the command box is always on the visible screen.
    func showPopover(under b: NSStatusBarButton) {
        state.refreshPermissionWait()
        popover.show(relativeTo: b.bounds, of: b, preferredEdge: .minY)
    }

    /// After the popover has finished appearing (its frame is final only then).
    func popoverDidShow(_ notification: Notification) { checkPopoverPlacement() }

    func checkPopoverPlacement() {
        guard popover.isShown, let pw = popover.contentViewController?.view.window else { return }
        let anchor = statusItem?.button.flatMap { b in b.window.map { $0.convertToScreen(b.convert(b.bounds, to: nil)) } }
        guard !CommandBox.placedOnScreen(window: pw.frame, anchor: anchor, screens: NSScreen.screens.map(\.frame)) else { return }
        showCommandPanel()
    }

    func showCommandPanel() {
        popover.performClose(nil)
        state.refreshPermissionWait()
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        if let p = commandPanel {
            // It may have been left on another screen or Space: bring it back into view.
            if let v = screen?.visibleFrame, !v.contains(p.frame) {
                p.setFrameOrigin(CommandBox.clamped(origin: CommandBox.floatingOrigin(size: p.frame.size, visibleFrame: v),
                                                    size: p.frame.size, visibleFrame: v))
            }
            p.makeKeyAndOrderFront(nil)
            return
        }
        let host = NSHostingController(rootView: PopoverView(
            state: state, openSettings: { [weak self] in self?.show("settings") },
            openHistory: { [weak self] in self?.show("history") }).background(P.surface))
        let p = NSPanel(contentViewController: host)
        p.styleMask = [.titled, .closable, .fullSizeContentView]
        p.title = "Jumpmaster"
        p.titleVisibility = .hidden
        p.titlebarAppearsTransparent = true
        p.level = .floating
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        p.setAccessibilityLabel("Jumpmaster command box")
        if let v = screen?.visibleFrame {
            p.setFrameOrigin(CommandBox.clamped(origin: CommandBox.floatingOrigin(size: p.frame.size, visibleFrame: v),
                                                size: p.frame.size, visibleFrame: v))
        }
        commandPanel = p
        p.makeKeyAndOrderFront(nil)
    }

    /// True when Esc can be heard: through the tap, or through the hot key registered here.
    func armEscStop() -> Bool {
        if UserInputTap.hearsKeys { return true }
        if escHotkey == nil {
            let h = Hotkey(id: 9, keyCode: UInt32(Keys.escapeKeyCode), modifiers: 0,
                           down: { [weak self] in self?.state.session?.userPressedEscape() }, up: {})
            escHotkey = h.registered ? h : nil
        }
        return escHotkey != nil
    }

    /// Talk (hold), open the command box, and the optional extra stop
    /// shortcut, from Settings. Esc twice is separate (the input tap) and always on.
    func registerShortcuts() {
        hotkey = nil
        stopHotkey = nil
        openHotkey = nil
        var taken: [String] = []
        let talk = state.companion.talk
        refreshIndicator()  // the tooltip names the chosen talk shortcut
        let h = Hotkey(id: 1, keyCode: UInt32(talk.keyCode), modifiers: talk.carbonModifiers,
                       down: { [weak self] in self?.state.startListening() },
                       up: { [weak self] in self?.state.stopListening() })
        if h.registered { hotkey = h } else { taken.append(talk.display) }
        if let stop = state.companion.stop {
            let s = Hotkey(id: 2, keyCode: UInt32(stop.keyCode), modifiers: stop.carbonModifiers,
                           down: { [weak self] in self?.state.stop() }, up: {})
            if s.registered { stopHotkey = s } else { taken.append(stop.display) }
        }
        // The open shortcut: refused when it is the talk or stop shortcut, or
        // one macOS holds itself; said so in Settings and onboarding.
        let c = state.companion
        var openProblem = CommandBox.openShortcutProblem(open: c.open, talk: c.talk, stop: c.stop,
                                                         systemHeld: c.open.map(systemHolds) ?? false)
        if let open = c.open, openProblem == nil {
            let o = Hotkey(id: 3, keyCode: UInt32(open.keyCode), modifiers: open.carbonModifiers,
                           down: { [weak self] in self?.sessionEntry() }, up: {})
            if o.registered {
                openHotkey = o
            } else {
                openProblem = CommandBox.openShortcutProblem(open: open, talk: c.talk, stop: c.stop,
                                                             systemHeld: false, registered: false)
            }
        }
        state.openShortcutNote = openProblem
        let held = systemHolds(talk)
        state.shortcutNote = !taken.isEmpty
            ? "\(taken.joined(separator: " and ")) is already used by another app. Pick another shortcut."
            : (held ? SystemShortcuts.note(talk) : nil)
    }

    func applicationWillTerminate(_ n: Notification) {
        state.session?.close()
        state.brain.stop()  // only stops a brain this app started
    }

    /// "Screen → OpenAI" next to the icon while frames stream, with the full
    /// sentence as tooltip and accessibility label; the bare icon otherwise.
    func refreshIndicator() {
        guard let item = statusItem, let b = item.button else { return }
        let activity = state.menuBarActivity
        b.image = StatusIcon.image(running: activity.isActive)
        let label = activity.displayLabel
        let word = label == .idle ? "" : ", \(label.word)"
        if state.status == .connected {
            item.length = NSStatusItem.variableLength
            b.imagePosition = .imageLeading
            b.title = " " + state.menuBarTitle
            b.toolTip = "\(state.sendingText). Hold \(state.companion.talk.display) to talk."
            b.setAccessibilityLabel("Jumpmaster\(word). \(state.sendingText)")
        } else {
            item.length = NSStatusItem.squareLength
            b.title = ""
            b.imagePosition = .imageOnly
            b.toolTip = "Jumpmaster: hold \(state.companion.talk.display) to talk. Not sending anything."
            b.setAccessibilityLabel("Jumpmaster\(word)")
        }
    }

    @objc func togglePopover() {
        guard let b = statusItem?.button else { return }
        if let e = NSApp.currentEvent, e.type == .rightMouseUp || e.modifierFlags.contains(.control) {
            popover.performClose(nil)
            statusMenu().popUp(positioning: nil, at: NSPoint(x: 0, y: b.bounds.height + 4), in: b)
            return
        }
        if popover.isShown {
            popover.performClose(nil)
        } else if commandBoxPresentation == .popover {
            showPopover(under: b)
        } else {
            showCommandPanel()
        }
    }

    /// Right-click (or Control-click) on the menu-bar icon.
    func statusMenu() -> NSMenu {
        let m = NSMenu()
        m.autoenablesItems = false
        if let u = updates {
            let check = NSMenuItem(title: u.menuTitle, action: #selector(UpdateController.menuAction), keyEquivalent: "")
            check.target = u
            check.isEnabled = u.menuEnabled
            m.addItem(check)
            if let old = u.installer.rollbackVersion {
                let back = NSMenuItem(title: "Go back to Jumpmaster \(old)…", action: #selector(UpdateController.rollbackAction),
                                      keyEquivalent: "")
                back.target = u
                m.addItem(back)
            }
            m.addItem(.separator())
        }
        let settings = NSMenuItem(title: "Settings…", action: #selector(openSettingsWindow), keyEquivalent: ",")
        settings.target = self
        m.addItem(settings)
        m.addItem(withTitle: "Quit Jumpmaster", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        return m
    }

    @objc func openSettingsWindow() { show("settings") }

    /// The app menu's update item follows the update phase (title, progress, enabled).
    func refreshUpdateItem() {
        guard let u = updates else { return }
        updateItem.title = u.menuTitle
        updateItem.isEnabled = u.menuEnabled
    }

    func show(_ name: String) {
        popover.performClose(nil)
        if let w = windows[name] {
            w.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let w = AppWindows.make(name, state: state) { [weak self] in
            self?.windows[name]?.close()
            if name != "disclosure" { self?.state.connect() }  // accepting connects by itself
        }
        w.isReleasedWhenClosed = false
        w.center()
        windows[name] = w
        w.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

enum AppWindows {
    static func make(_ name: String, state: AppState, onboardingDone: @escaping () -> Void = {}) -> NSWindow {
        let view: AnyView
        var style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable]
        var title = "Jumpmaster"
        switch name {
        case "onboarding":
            view = AnyView(OnboardingView(state: state, finish: onboardingDone))
            style.insert(.fullSizeContentView)
        case "settings":
            view = AnyView(SettingsView(state: state))
            title = "Settings"
            style.insert(.fullSizeContentView)
        case "history":
            view = AnyView(HistoryView(state: state))
            title = "History"
            style.insert(.fullSizeContentView)
        case "disclosure":
            view = AnyView(DisclosureView(state: state, done: onboardingDone))
            title = "What Jumpmaster sends"
        default:
            view = AnyView(PopoverView(state: state).background(.regularMaterial))
        }
        let host = NSHostingController(rootView: view)
        let w = NSWindow(contentViewController: host)
        w.styleMask = style
        w.title = title
        if name == "onboarding" {
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
        }
        if name == "settings" || name == "history" {
            // Quiet chrome like the mock: no visible title, content runs under the bar.
            w.titleVisibility = .hidden
            w.titlebarAppearsTransparent = true
        }
        return w
    }
}

/// Menu-bar icon: template outline, with a coloured dot during tasks or microphone capture.
enum StatusIcon {
    static func image(running: Bool) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let img = NSImage(size: size, flipped: true) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            Logo.draw(in: NSRect(x: 1, y: 0.5, width: 16, height: 16), color: .black, context: ctx)
            if running {
                NSColor(hex: Brand.primary).setFill()
                NSBezierPath(ovalIn: NSRect(x: 13, y: 13, width: 4, height: 4)).fill()
            }
            return true
        }
        img.isTemplate = !running
        return img
    }
}

/// Global hotkey with press and release (push to talk), via Carbon.
final class Hotkey {
    var ref: EventHotKeyRef?
    var handler: EventHandlerRef?
    let id: UInt32
    let down: () -> Void
    let up: () -> Void
    /// False when another app already registered the same shortcut.
    private(set) var registered = false

    init(id: UInt32, keyCode: UInt32, modifiers: UInt32, down: @escaping () -> Void, up: @escaping () -> Void) {
        self.id = id
        self.down = down
        self.up = up
        var types = [EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
                     EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))]
        let me = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, data in
            guard let data, let event else { return OSStatus(eventNotHandledErr) }
            let hk = Unmanaged<Hotkey>.fromOpaque(data).takeUnretainedValue()
            var hid = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &hid)
            // Each shortcut has its own handler: pass the others' events on.
            guard hid.id == hk.id else { return OSStatus(eventNotHandledErr) }
            if GetEventKind(event) == UInt32(kEventHotKeyPressed) { hk.down() } else { hk.up() }
            return noErr
        }, 2, &types, me, &handler)
        let status = RegisterEventHotKey(keyCode, modifiers, EventHotKeyID(signature: OSType(0x4646_4C4C), id: id),
                                         GetApplicationEventTarget(), 0, &ref)
        registered = status == noErr
    }

    deinit {
        if let ref { UnregisterEventHotKey(ref) }
        if let handler { RemoveEventHandler(handler) }
    }
}

// MARK: - Entry

let argv = CommandLine.arguments
let app = NSApplication.shared
if let i = argv.firstIndex(of: "--render-onboarding"), i + 1 < argv.count {
    exit(MainActor.assumeIsolated { OnboardingRender.run(to: argv[i + 1]) } ? 0 : 1)
} else if let i = argv.firstIndex(of: "--shot"), i + 1 < argv.count {
    Shots.run(name: argv[i + 1], argv: argv)
} else if let i = argv.firstIndex(of: "--self-test"), i + 1 < argv.count {
    SelfTest.run(outDir: argv[i + 1])
} else {
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
