import Foundation

/// The data folder (`~/.jumpmaster`) and the one way to create a folder that
/// holds Jumpmaster's own data. Same rules as the brain's `datadir.py`:
/// the folder and every folder made inside it are owner-only (0700).
/// `DataDirGuardTests` fails on a bare `createDirectory` anywhere else.
public enum DataDir {
    public static let name = ".jumpmaster"
    /// How the folder is written in messages.
    public static let display = "~/" + name
    /// The Application Support and Logs folder name.
    public static let supportName = "Jumpmaster"

    public static var url: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(name)
    }
    /// ~/Library/Application Support/Jumpmaster (history, brain.json, updates).
    public static var supportURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent(supportName)
    }

    public struct NotPrivate: Error, Equatable, CustomStringConvertible {
        public let path: String
        public var description: String { "\(path) must be private (0700)" }
    }

    /// Make `url` an owner-only folder and return it.
    ///
    /// Missing: created with 0700, and so is every missing parent. Existing,
    /// ours, and not writable by group or others: tightened to 0700.
    /// Existing and owned by someone else, or writable by others: throws
    /// `NotPrivate` and leaves the folder as it is. `adopt: false` leaves an
    /// existing folder exactly as it is (a folder the user chose).
    @discardableResult
    public static func ensurePrivate(_ url: URL, adopt: Bool = true, fm: FileManager = .default) throws -> URL {
        var isDir: ObjCBool = false
        if !fm.fileExists(atPath: url.path, isDirectory: &isDir) {
            let parent = url.deletingLastPathComponent()
            if parent.path != url.path, !fm.fileExists(atPath: parent.path) {
                try ensurePrivate(parent, adopt: adopt, fm: fm)
            }
            do {
                try fm.createDirectory(at: url, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
                // The creation mode is cut by the umask: set it for certain.
                try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
                return url
            } catch CocoaError.fileWriteFileExists {
                // Another process made it first: checked below like any existing folder.
                _ = fm.fileExists(atPath: url.path, isDirectory: &isDir)
            }
        }
        guard isDir.boolValue else { throw CocoaError(.fileWriteFileExists) }
        guard adopt else { return url }
        let attrs = try fm.attributesOfItem(atPath: url.path)
        let owner = (attrs[.ownerAccountID] as? NSNumber)?.uint32Value
        let mode = (attrs[.posixPermissions] as? NSNumber)?.intValue ?? 0o777
        guard owner == getuid(), mode & 0o022 == 0 else { throw NotPrivate(path: url.path) }
        if mode & 0o777 != 0o700 {
            try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
        }
        return url
    }
}
