import AppKit
import Testing
@testable import JumpmasterApp

/// Cmd+V into the API key field works only while the (hidden) main menu has
/// an Edit menu whose items send the standard editing selectors to the first
/// responder. Losing any of them is the "cannot paste a key" bug again.
@MainActor @Suite struct EditMenuTests {
    static let expected: [(title: String, selector: String, key: String, shift: Bool)] = [
        ("Undo", "undo:", "z", false), ("Redo", "redo:", "z", true),
        ("Cut", "cut:", "x", false), ("Copy", "copy:", "c", false),
        ("Paste", "paste:", "v", false), ("Select All", "selectAll:", "a", false),
    ]

    func installedEditMenu() throws -> NSMenu {
        _ = NSApplication.shared
        MainMenu.install(updateItem: NSMenuItem(title: "Check for Updates…", action: nil, keyEquivalent: ""))
        let main = try #require(NSApp.mainMenu)
        return try #require(main.items.compactMap(\.submenu).first { $0.title == "Edit" })
    }

    @Test func mainMenuHasAnEditMenuWithTheStandardSelectors() throws {
        let edit = try installedEditMenu()
        for e in Self.expected {
            let item = try #require(edit.items.first { $0.title == e.title }, "no \(e.title) item")
            #expect(item.action == Selector(e.selector), "\(e.title) sends \(String(describing: item.action))")
            #expect(item.target == nil, "\(e.title) must go to the first responder")
            #expect(item.keyEquivalent.lowercased() == e.key)
            let shifted = item.keyEquivalent != item.keyEquivalent.lowercased() || item.keyEquivalentModifierMask.contains(.shift)
            #expect(shifted == e.shift, "\(e.title) shift")
            #expect(item.keyEquivalentModifierMask.contains(.command))
        }
    }

    @Test func pasteReachesAFocusedSecureFieldThroughTheMenu() throws {
        let edit = try installedEditMenu()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 60), styleMask: [.titled], backing: .buffered, defer: false)
        let field = NSSecureTextField(frame: NSRect(x: 10, y: 10, width: 280, height: 24))
        window.contentView?.addSubview(field)
        #expect(window.makeFirstResponder(field))
        // The field editor (first responder) answers each selector the menu sends.
        let responder = try #require(window.firstResponder)
        for e in Self.expected where e.selector != "undo:" && e.selector != "redo:" {
            #expect(responder.responds(to: Selector(e.selector)), "the key field does not take \(e.selector)")
        }
        let paste = try #require(edit.items.first { $0.title == "Paste" })
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        board.setString("sk-test-pasted-key", forType: .string)
        // Send what Cmd+V sends, from our own pasteboard so the user's clipboard is untouched.
        let editor = try #require(responder as? NSTextView)
        #expect(editor.readSelection(from: board))
        #expect(field.stringValue == "sk-test-pasted-key")
        #expect(paste.action == #selector(NSText.paste(_:)))
    }

    @Test func theAppInstallsTheMenuAtLaunch() throws {
        let src = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/JumpmasterApp/main.swift")
        let text = try String(contentsOf: src, encoding: .utf8)
        let launch = try #require(text.range(of: "func applicationDidFinishLaunching"))
        #expect(text[launch.upperBound...].contains("installMenu()"))
    }
}
