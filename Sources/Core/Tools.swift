import Foundation
import AppKit
import Security

// MARK: - Folder sizes

enum FolderSize {
    /// Allocated size of a file or folder tree. Cancels when `isCancelled` returns true.
    static func of(_ url: URL, isCancelled: () -> Bool = { false }) -> Double {
        let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .isRegularFileKey]
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else { return 0 }
        if !isDir.boolValue {
            let v = try? url.resourceValues(forKeys: keys)
            return Double(v?.totalFileAllocatedSize ?? v?.fileAllocatedSize ?? 0)
        }
        guard let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(keys),
                                                     options: [], errorHandler: { _, _ in true }) else { return 0 }
        var total = 0.0
        var n = 0
        for case let f as URL in e {
            n += 1
            if n % 500 == 0 && isCancelled() { break }
            guard let v = try? f.resourceValues(forKeys: keys), v.isRegularFile == true else { continue }
            total += Double(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
        }
        return total
    }
}

// MARK: - Storage bubbles (home folder)

struct StorageItem: Identifiable, Hashable {
    var id: String { url.path }
    var url: URL
    var name: String
    var size: Double
}

enum StorageScanner {
    static func scanHome(progress: @escaping (StorageItem) -> Void) {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let children = (try? FileManager.default.contentsOfDirectory(at: home, includingPropertiesForKeys: nil,
                                                                      options: [.skipsHiddenFiles])) ?? []
        for c in children {
            let size = FolderSize.of(c)
            if size > 50e6 { progress(StorageItem(url: c, name: c.lastPathComponent, size: size)) }
        }
        let trash = home.appendingPathComponent(".Trash")
        let t = FolderSize.of(trash)
        if t > 50e6 { progress(StorageItem(url: trash, name: "Trash", size: t)) }
    }
}

// MARK: - Cleanup

struct CleanupTarget: Identifiable {
    enum Kind: String, CaseIterable { case caches = "Caches", logs = "Logs", xcode = "Xcode junk", installers = "Old installers", trash = "Trash" }
    var id: Kind { kind }
    var kind: Kind
    var urls: [URL]
    var size: Double
    var icon: String {
        switch kind {
        case .caches: return "shippingbox.fill"
        case .logs: return "doc.text.fill"
        case .xcode: return "hammer.fill"
        case .installers: return "opticaldiscdrive.fill"
        case .trash: return "trash.fill"
        }
    }
}

enum Cleaner {
    private static var home: URL { FileManager.default.homeDirectoryForCurrentUser }

    static func items(for kind: CleanupTarget.Kind) -> [URL] {
        let fm = FileManager.default
        func kids(_ path: String) -> [URL] {
            let u = home.appendingPathComponent(path)
            return (try? fm.contentsOfDirectory(at: u, includingPropertiesForKeys: nil)) ?? []
        }
        switch kind {
        case .caches:
            // Skip caches of system parts that rebuild slowly or that macOS protects.
            return kids("Library/Caches").filter { !$0.lastPathComponent.hasPrefix("com.apple.") && $0.lastPathComponent != "CloudKit" }
        case .logs:
            return kids("Library/Logs")
        case .xcode:
            return kids("Library/Developer/Xcode/DerivedData") + kids("Library/Developer/Xcode/iOS DeviceSupport")
                + kids("Library/Developer/CoreSimulator/Caches")
        case .installers:
            let cutoff = Date().addingTimeInterval(-14 * 86400)
            return kids("Downloads").filter { u in
                let ext = u.pathExtension.lowercased()
                guard ["dmg", "pkg", "mpkg", "iso", "xip"].contains(ext) else { return false }
                let d = (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date()
                return d < cutoff
            }
        case .trash:
            return kids(".Trash")
        }
    }

    static func scan() -> [CleanupTarget] {
        CleanupTarget.Kind.allCases.map { kind in
            let urls = items(for: kind)
            let size = urls.reduce(0.0) { $0 + FolderSize.of($1) }
            return CleanupTarget(kind: kind, urls: urls, size: size)
        }
    }

    /// Moves items to the Trash (the Trash itself is emptied). Returns bytes freed.
    @discardableResult
    static func clean(_ t: CleanupTarget) -> Double {
        var freed = 0.0
        for u in t.urls {
            let s = FolderSize.of(u)
            do {
                if t.kind == .trash { try FileManager.default.removeItem(at: u) }
                else { try FileManager.default.trashItem(at: u, resultingItemURL: nil) }
                freed += s
            } catch { continue }
        }
        return freed
    }
}

// MARK: - Uninstaller

struct InstalledApp: Identifiable, Hashable {
    var id: String { url.path }
    var url: URL
    var name: String
    var bundleID: String
    var size: Double
    var lastUsed: Date?
    var isApple: Bool
    var icon: NSImage { NSWorkspace.shared.icon(forFile: url.path) }

    static func == (a: InstalledApp, b: InstalledApp) -> Bool { a.url == b.url }
    func hash(into h: inout Hasher) { h.combine(url) }
}

struct Leftover: Identifiable, Hashable {
    var id: String { url.path }
    var url: URL
    var size: Double
}

enum Uninstaller {
    static func installedApps() -> [InstalledApp] {
        let dirs = [URL(fileURLWithPath: "/Applications"),
                    FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications")]
        var out: [InstalledApp] = []
        for d in dirs {
            guard let items = try? FileManager.default.contentsOfDirectory(at: d, includingPropertiesForKeys: nil) else { continue }
            for u in items where u.pathExtension == "app" {
                let b = Bundle(url: u)
                let id = b?.bundleIdentifier ?? ""
                let name = (b?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                    ?? (b?.object(forInfoDictionaryKey: "CFBundleName") as? String)
                    ?? u.deletingPathExtension().lastPathComponent
                let used = (try? u.resourceValues(forKeys: [.contentAccessDateKey]))?.contentAccessDate
                out.append(InstalledApp(url: u, name: name, bundleID: id, size: 0, lastUsed: used,
                                        isApple: id.hasPrefix("com.apple.")))
            }
        }
        return out.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Files an app leaves behind in ~/Library, matched by bundle ID (and exact app name for support folders).
    static func leftovers(for app: InstalledApp) -> [Leftover] {
        guard !app.bundleID.isEmpty else { return [] }
        let lib = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library")
        let id = app.bundleID
        var candidates: [URL] = [
            lib.appendingPathComponent("Application Support/\(id)"),
            lib.appendingPathComponent("Application Support/\(app.name)"),
            lib.appendingPathComponent("Caches/\(id)"),
            lib.appendingPathComponent("Preferences/\(id).plist"),
            lib.appendingPathComponent("Containers/\(id)"),
            lib.appendingPathComponent("Saved Application State/\(id).savedState"),
            lib.appendingPathComponent("HTTPStorages/\(id)"),
            lib.appendingPathComponent("HTTPStorages/\(id).binarycookies"),
            lib.appendingPathComponent("WebKit/\(id)"),
            lib.appendingPathComponent("Logs/\(app.name)"),
            lib.appendingPathComponent("Cookies/\(id).binarycookies"),
        ]
        for folder in ["LaunchAgents", "Group Containers", "Application Scripts"] {
            let dir = lib.appendingPathComponent(folder)
            let items = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
            candidates += items.filter { $0.lastPathComponent.contains(id) }
        }
        var seen = Set<String>()
        return candidates.compactMap { u in
            guard !seen.contains(u.path), FileManager.default.fileExists(atPath: u.path) else { return nil }
            seen.insert(u.path)
            return Leftover(url: u, size: FolderSize.of(u))
        }
    }

    /// Moves the app and its leftovers to the Trash. Returns what could not be moved.
    static func uninstall(_ app: InstalledApp, leftovers: [Leftover]) -> [URL] {
        var failed: [URL] = []
        for u in [app.url] + leftovers.map(\.url) {
            do { try FileManager.default.trashItem(at: u, resultingItemURL: nil) }
            catch { failed.append(u) }
        }
        return failed
    }
}

// MARK: - Protection (basic heuristic scan, not an antivirus engine)

struct Finding: Identifiable, Hashable {
    enum Severity: Int, Comparable { case info = 0, warning = 1, threat = 2
        static func < (a: Severity, b: Severity) -> Bool { a.rawValue < b.rawValue } }
    var id: String { url.path + reason }
    var url: URL
    var title: String
    var reason: String
    var severity: Severity
    var removable: Bool
}

enum ProtectionScanner {
    /// Name fragments of well-known Mac adware / PUP families and their launch items.
    static let knownBad: [String] = [
        "adload", "pirrit", "genieo", "shlayer", "bundlore", "vsearch", "spigot", "crossrider", "installmac",
        "mackeeper", "advancedmaccleaner", "advanced mac cleaner", "macautofixer", "mac auto fixer", "mughthesec",
        "searchmine", "searchbaron", "safefinder", "operativeupdate", "weknow", "chumsearch", "macsearch",
        "mymacupdater", "smartsearch", "globalsearch", "searchmarquis", "trovi", "conduit", "pcvark",
        "com.pcv.", "com.mackeeper", "com.adloadx", "maxofferdeal", "lnkd.update", "com.genieo", "com.vsearch",
    ]

    private static func signature(of path: String) -> (signed: Bool, valid: Bool, apple: Bool, adhoc: Bool) {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(URL(fileURLWithPath: path) as CFURL, [], &code) == errSecSuccess, let c = code else {
            return (false, false, false, false)
        }
        var info: CFDictionary?
        SecCodeCopySigningInformation(c, SecCSFlags(rawValue: kSecCSSigningInformation), &info)
        let d = info as? [String: Any] ?? [:]
        let signed = d[kSecCodeInfoIdentifier as String] != nil
        let flags = (d[kSecCodeInfoFlags as String] as? NSNumber)?.uint32Value ?? 0
        let adhoc = flags & 0x2 != 0      // kSecCodeSignatureAdhoc
        let valid = SecStaticCodeCheckValidity(c, [], nil) == errSecSuccess
        var req: SecRequirement?
        var apple = false
        if SecRequirementCreateWithString("anchor apple" as CFString, [], &req) == errSecSuccess, let r = req {
            apple = SecStaticCodeCheckValidity(c, [], r) == errSecSuccess
        }
        return (signed, valid, apple, adhoc)
    }

    private static func matchesKnownBad(_ s: String) -> Bool {
        let l = s.lowercased()
        return knownBad.contains { l.contains($0) }
    }

    static func scan(progress: (Double) -> Void) -> [Finding] {
        var out: [Finding] = []
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let launchDirs = [home.appendingPathComponent("Library/LaunchAgents"),
                          URL(fileURLWithPath: "/Library/LaunchAgents"),
                          URL(fileURLWithPath: "/Library/LaunchDaemons")]
        // 1. Persistence: launch agents / daemons.
        for (i, dir) in launchDirs.enumerated() {
            progress(Double(i) / 6)
            let plists = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil))?.filter { $0.pathExtension == "plist" } ?? []
            for p in plists {
                let name = p.deletingPathExtension().lastPathComponent
                let dict = NSDictionary(contentsOf: p) as? [String: Any] ?? [:]
                let prog = (dict["Program"] as? String) ?? ((dict["ProgramArguments"] as? [String])?.first ?? "")
                let userOwned = dir.path.hasPrefix(home.path)
                if matchesKnownBad(name) || matchesKnownBad(prog) {
                    out.append(Finding(url: p, title: name, reason: "Known adware launch item", severity: .threat, removable: userOwned))
                    continue
                }
                guard !prog.isEmpty, fm.fileExists(atPath: prog) else {
                    if !prog.isEmpty {
                        out.append(Finding(url: p, title: name, reason: "Launch item points to a missing program", severity: .info, removable: userOwned))
                    }
                    continue
                }
                let sig = signature(of: prog)
                if name.hasPrefix("com.apple.") && !sig.apple && !dir.path.hasPrefix("/System") {
                    out.append(Finding(url: p, title: name, reason: "Pretends to be Apple but isn't signed by Apple", severity: .threat, removable: userOwned))
                } else if !sig.signed || sig.adhoc {
                    out.append(Finding(url: p, title: name, reason: "Runs an unsigned program at login", severity: .warning, removable: userOwned))
                } else if !sig.valid {
                    out.append(Finding(url: p, title: name, reason: "Signature is broken (modified program)", severity: .warning, removable: userOwned))
                }
            }
        }
        // 2. Applications.
        progress(0.5)
        let apps = Uninstaller.installedApps()
        for (i, a) in apps.enumerated() {
            if i % 10 == 0 { progress(0.5 + 0.45 * Double(i) / Double(max(1, apps.count))) }
            if matchesKnownBad(a.name) || matchesKnownBad(a.bundleID) {
                out.append(Finding(url: a.url, title: a.name, reason: "Known adware / unwanted app", severity: .threat, removable: true))
                continue
            }
            let sig = signature(of: a.url.path)
            if sig.signed && !sig.valid && !sig.adhoc {
                out.append(Finding(url: a.url, title: a.name, reason: "App signature is broken (app was modified)", severity: .warning, removable: true))
            }
        }
        // 3. Browser extension folders with known-bad names.
        let extDirs = ["Library/Application Support/Google/Chrome/Default/Extensions",
                       "Library/Safari/Extensions"]
        for d in extDirs {
            let items = (try? fm.contentsOfDirectory(at: home.appendingPathComponent(d), includingPropertiesForKeys: nil)) ?? []
            for e in items where matchesKnownBad(e.lastPathComponent) {
                out.append(Finding(url: e, title: e.lastPathComponent, reason: "Known adware browser extension", severity: .threat, removable: true))
            }
        }
        progress(1)
        return out.sorted { $0.severity > $1.severity }
    }

    static func remove(_ f: Finding) -> Bool {
        (try? FileManager.default.trashItem(at: f.url, resultingItemURL: nil)) != nil
    }
}
