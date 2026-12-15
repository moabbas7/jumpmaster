import AppKit
import JumpmasterCore
import Testing
@testable import JumpmasterApp

@MainActor @Suite struct DockSettingTests {
    @Test func showInDockIsOffByDefaultPersistsAndTellsTheApp() {
        let suite = "io.github.moabbas7.jumpmaster.app.dock-tests"
        guard let store = UserDefaults(suiteName: suite) else { return }
        store.removePersistentDomain(forName: suite)
        defer { store.removePersistentDomain(forName: suite) }
        let state = AppState(store: store)
        #expect(!state.showInDock)
        var told = 0
        state.dockChanged = { told += 1 }
        state.showInDock = true
        #expect(told == 1)
        #expect(store.bool(forKey: "showInDock"))
        #expect(AppState(store: store).showInDock)
        state.showInDock = false
        #expect(told == 2 && !AppState(store: store).showInDock)
    }

    @Test func theSettingMapsToTheActivationPolicy() {
        #expect(DockPresence.policy(showInDock: true) == .regular)
        #expect(DockPresence.policy(showInDock: false) == .accessory)
    }

    @Test func dockClickAndShortcutStartOrStop() {
        #expect(SessionEntry.action(onboarded: false, taskRunning: false) == .onboarding)
        #expect(SessionEntry.action(onboarded: false, taskRunning: true) == .onboarding)
        #expect(SessionEntry.action(onboarded: true, taskRunning: false) == .open)
        #expect(SessionEntry.action(onboarded: true, taskRunning: true) == .stop)
    }

    @Test func theDockAndTheOpenShortcutShareOneEntryPoint() throws {
        let src = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/JumpmasterApp/main.swift")
        let text = try String(contentsOf: src, encoding: .utf8)
        let reopen = try #require(text.range(of: "func applicationShouldHandleReopen"))
        #expect(text[reopen.upperBound...].prefix(200).contains("sessionEntry()"))
        #expect(text.contains("down: { [weak self] in self?.sessionEntry() }"))
    }
}
