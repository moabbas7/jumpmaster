import Foundation
import Testing
@testable import JumpmasterCore

@Suite struct DataDirTests {
    static func scratch() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("jm-datadir-\(UUID().uuidString.prefix(8))")
    }
    static func mode(_ url: URL) -> Int {
        ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.posixPermissions] as? NSNumber)?.intValue ?? -1
    }

    @Test func aNewFolderAndItsNewParentsArePrivateUnderALooseUmask() throws {
        let root = Self.scratch()
        defer { try? FileManager.default.removeItem(at: root) }
        for mask: mode_t in [0o002, 0o022] {
            let old = umask(mask)
            defer { umask(old) }
            let leaf = root.appendingPathComponent("m\(mask)/a/b")
            try DataDir.ensurePrivate(leaf)
            #expect(Self.mode(leaf) == 0o700)
            #expect(Self.mode(leaf.deletingLastPathComponent()) == 0o700)
        }
    }

    @Test func aFolderOthersCouldOnlyReadIsTightened() throws {
        let fm = FileManager.default
        for loose in [0o755, 0o750, 0o711] {
            let d = Self.scratch()
            defer { try? fm.removeItem(at: d) }
            try fm.createDirectory(at: d, withIntermediateDirectories: true)
            try fm.setAttributes([.posixPermissions: loose], ofItemAtPath: d.path)
            try DataDir.ensurePrivate(d)
            #expect(Self.mode(d) == 0o700)
        }
    }

    @Test func aFolderOthersCouldWriteIsRefusedAndLeftAlone() throws {
        let fm = FileManager.default
        for unsafe in [0o775, 0o777, 0o757, 0o702] {
            let d = Self.scratch()
            defer { try? fm.removeItem(at: d) }
            try fm.createDirectory(at: d, withIntermediateDirectories: true)
            try fm.setAttributes([.posixPermissions: unsafe], ofItemAtPath: d.path)
            #expect(throws: DataDir.NotPrivate(path: d.path)) { try DataDir.ensurePrivate(d) }
            #expect(Self.mode(d) == unsafe)
        }
    }

    @Test func adoptFalseKeepsAFolderTheUserChose() throws {
        let fm = FileManager.default
        let d = Self.scratch()
        defer { try? fm.removeItem(at: d) }
        try fm.createDirectory(at: d, withIntermediateDirectories: true)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: d.path)
        try DataDir.ensurePrivate(d, adopt: false)
        #expect(Self.mode(d) == 0o755)
        let new = d.appendingPathComponent("new")
        try DataDir.ensurePrivate(new, adopt: false)
        #expect(Self.mode(new) == 0o700)
    }

    @Test func theErrorReadsLikeTheBrains() {
        #expect(DataDir.NotPrivate(path: "/x").description == "/x must be private (0700)")
        #expect(BrainLaunch.explain(logTail: "PermissionError: ~/.jumpmaster must be private (0700)", port: 8765)
            .contains("chmod 700 \(DataDir.display)"))
        #expect(DataDir.display == "~/.jumpmaster")
    }
}

/// No folder is made behind the back of `DataDir.ensurePrivate`, and the data
/// folder's name is spelled in one place.
@Suite struct DataDirGuardTests {
    static let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Sources")

    static func swiftFiles() -> [(String, String)] {
        let e = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)
        var out: [(String, String)] = []
        while let u = e?.nextObject() as? URL {
            guard u.pathExtension == "swift", let s = try? String(contentsOf: u, encoding: .utf8) else { continue }
            out.append((u.path.replacingOccurrences(of: sources.path + "/", with: ""), s))
        }
        return out
    }

    @Test func everyFolderIsMadeByEnsurePrivate() {
        var found: [String] = []
        for (rel, text) in Self.swiftFiles() where rel != "JumpmasterCore/DataDir.swift" {
            for (n, line) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated()
            where line.contains("createDirectory(") || line.contains("mkdir(") {
                found.append("\(rel):\(n + 1): \(line.trimmingCharacters(in: .whitespaces))")
            }
        }
        #expect(found.isEmpty, "use DataDir.ensurePrivate:\n\(found.joined(separator: "\n"))")
        #expect(Self.swiftFiles().count > 50)  // the scan found the sources
    }

    @Test func theDataFolderNameIsSpelledInOnePlace() {
        var found: [String] = []
        for (rel, text) in Self.swiftFiles() where rel != "JumpmasterCore/DataDir.swift" {
            for (n, line) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated()
            where line.contains("\".jumpmaster\"") || line.contains("~/.jumpmaster") || line.contains("/.jumpmaster/") {
                found.append("\(rel):\(n + 1): \(line.trimmingCharacters(in: .whitespaces).prefix(100))")
            }
        }
        #expect(found.isEmpty, "use DataDir.url / DataDir.display:\n\(found.joined(separator: "\n"))")
    }
}
