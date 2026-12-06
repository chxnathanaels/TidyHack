#if TIDYHACK
import SwiftUI
import AppKit

// MARK: - Cleanup

struct NCleanup: View {
    @State private var targets: [CleanupTarget] = []
    @State private var selected: Set<CleanupTarget.Kind> = [.caches, .logs, .xcode]
    @State private var busy = false
    @State private var freed: Double?
    @State private var confirm = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Button("Scan") { scan() }.disabled(busy)
                Button("Move to Trash") { confirm = true }
                    .buttonStyle(.borderedProminent)
                    .disabled(busy || targets.isEmpty || selected.isEmpty)
                if busy { ProgressView().controlSize(.small) }
                Spacer()
                if let f = freed { Text("Freed \(Fmt.bytes(f))").foregroundStyle(.secondary) }
            }
            NSection(title: "Items") {
                if targets.isEmpty {
                    Text("Scan to find caches, logs, Xcode data, old installers and Trash contents.").foregroundStyle(.secondary)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(targets) { t in
                            Toggle(isOn: Binding(get: { selected.contains(t.kind) },
                                                 set: { on in if on { selected.insert(t.kind) } else { selected.remove(t.kind) } })) {
                                HStack {
                                    Label(t.kind.rawValue, systemImage: t.icon)
                                    Spacer()
                                    Text("\(t.urls.count) items · \(Fmt.bytes(t.size))").foregroundStyle(.secondary).monospacedDigit()
                                }
                            }
                            .toggleStyle(.checkbox)
                        }
                        Divider()
                        HStack { Spacer(); Text("Selected: \(Fmt.bytes(selectedSize))").font(.headline) }
                    }
                }
            }
            Text("Items are moved to the Trash. Choosing Trash empties it. Some folders need Full Disk Access.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .confirmationDialog("Move \(Fmt.bytes(selectedSize)) to the Trash?", isPresented: $confirm) {
            Button("Move to Trash", role: .destructive) { clean() }
        }
        .nPage()
    }

    private var selectedSize: Double { targets.filter { selected.contains($0.kind) }.reduce(0) { $0 + $1.size } }

    private func scan() {
        busy = true; freed = nil
        DispatchQueue.global(qos: .userInitiated).async {
            let t = Cleaner.scan()
            DispatchQueue.main.async { targets = t; busy = false }
        }
    }

    private func clean() {
        let chosen = targets.filter { selected.contains($0.kind) }
        busy = true
        DispatchQueue.global(qos: .userInitiated).async {
            let total = chosen.reduce(0.0) { $0 + Cleaner.clean($1) }
            DispatchQueue.main.async { freed = total; targets = []; busy = false }
        }
    }
}

// MARK: - Applications (uninstaller)

struct NApps: View {
    @State private var apps: [InstalledApp] = []
    @State private var search = ""
    @State private var selection: InstalledApp.ID?
    @State private var leftovers: [Leftover] = []
    @State private var appSize: Double = 0
    @State private var hideApple = true
    @State private var confirm = false
    @State private var message: String?

    private var shown: [InstalledApp] {
        apps.filter { (!hideApple || !$0.isApple) && (search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)) }
    }
    private var selected: InstalledApp? { apps.first { $0.id == selection } }

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                List(shown, selection: $selection) { a in
                    HStack(spacing: 8) {
                        Image(nsImage: a.icon).resizable().frame(width: 20, height: 20)
                        Text(a.name)
                    }
                    .tag(a.id)
                }
                Divider()
                Toggle("Hide Apple apps", isOn: $hideApple).toggleStyle(.checkbox).padding(8)
            }
            .frame(minWidth: 240, idealWidth: 280)
            Group {
                if let a = selected {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack(spacing: 12) {
                                Image(nsImage: a.icon).resizable().frame(width: 64, height: 64)
                                VStack(alignment: .leading) {
                                    Text(a.name).font(.title2.weight(.semibold))
                                    Text(a.bundleID).foregroundStyle(.secondary).font(.caption)
                                }
                            }
                            NSection(title: "Size") {
                                Form {
                                    LabeledContent("Application", value: Fmt.bytes(appSize))
                                    LabeledContent("Leftovers", value: Fmt.bytes(leftovers.reduce(0) { $0 + $1.size }))
                                    LabeledContent("Last opened", value: a.lastUsed.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "–")
                                }
                            }
                            NSection(title: "Files that will be removed") {
                                VStack(alignment: .leading, spacing: 4) {
                                    fileRow(a.url, appSize)
                                    ForEach(leftovers) { l in fileRow(l.url, l.size) }
                                }
                            }
                            if a.isApple {
                                Text("Apple apps are part of macOS and can't be removed here.").foregroundStyle(.secondary)
                            } else {
                                Button("Move to Trash", role: .destructive) { confirm = true }.buttonStyle(.borderedProminent)
                            }
                            if let m = message { Text(m).foregroundStyle(.secondary) }
                        }
                        .padding(20)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .confirmationDialog("Move \(a.name) and its files to the Trash?", isPresented: $confirm) {
                        Button("Move to Trash", role: .destructive) { uninstall(a) }
                    }
                } else {
                    Text("Select an application").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(minWidth: 380)
        }
        .searchable(text: $search, placement: .toolbar)
        .onAppear { if apps.isEmpty { load() } }
        .onChange(of: selection) { _ in if let a = selected { inspect(a) } }
    }

    private func fileRow(_ u: URL, _ size: Double) -> some View {
        HStack {
            Text(u.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")).font(.system(.caption, design: .monospaced)).lineLimit(1).truncationMode(.middle)
            Spacer()
            Text(Fmt.bytes(size)).font(.caption).monospacedDigit().foregroundStyle(.secondary)
            Button { NSWorkspace.shared.activateFileViewerSelecting([u]) } label: { Image(systemName: "magnifyingglass") }.buttonStyle(.borderless)
        }
    }

    private func load() {
        DispatchQueue.global(qos: .userInitiated).async {
            let a = Uninstaller.installedApps()
            DispatchQueue.main.async { apps = a }
        }
    }

    private func inspect(_ a: InstalledApp) {
        leftovers = []; appSize = 0; message = nil
        DispatchQueue.global(qos: .userInitiated).async {
            let l = Uninstaller.leftovers(for: a)
            let s = FolderSize.of(a.url)
            DispatchQueue.main.async { if selection == a.id { leftovers = l; appSize = s } }
        }
    }

    private func uninstall(_ a: InstalledApp) {
        let failed = Uninstaller.uninstall(a, leftovers: leftovers)
        if failed.isEmpty {
            apps.removeAll { $0 == a }
            selection = nil
        } else {
            message = "\(failed.count) item(s) could not be moved. Check Full Disk Access, or remove them in Finder."
        }
    }
}

// MARK: - Protection

struct NProtection: View {
    @State private var findings: [Finding] = []
    @State private var scanning = false
    @State private var progress = 0.0
    @State private var scanned = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Button(scanning ? "Scanning…" : "Scan") { scan() }.buttonStyle(.borderedProminent).disabled(scanning)
                if scanning { ProgressView(value: progress).frame(width: 200) }
                Spacer()
                if scanned {
                    let t = findings.filter { $0.severity == .threat }.count
                    Text(t == 0 ? "No threats found" : "\(t) threat(s) found").foregroundStyle(t == 0 ? Color.secondary : Color.red)
                }
            }
            NSection(title: "Results") {
                if !scanned {
                    Text("Checks login items and launch daemons, installed apps and browser extensions.").foregroundStyle(.secondary)
                } else if findings.isEmpty {
                    Label("Nothing suspicious found", systemImage: "checkmark.shield").foregroundStyle(.green)
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(findings) { f in
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: f.severity == .threat ? "exclamationmark.octagon.fill" : (f.severity == .warning ? "exclamationmark.triangle.fill" : "info.circle"))
                                    .foregroundStyle(f.severity == .threat ? .red : (f.severity == .warning ? .orange : .secondary))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(f.title).font(.body.weight(.medium))
                                    Text(f.reason).font(.caption).foregroundStyle(.secondary)
                                    Text(f.url.path).font(.system(.caption2, design: .monospaced)).foregroundStyle(.tertiary).lineLimit(1).truncationMode(.middle)
                                }
                                Spacer()
                                Button("Reveal") { NSWorkspace.shared.activateFileViewerSelecting([f.url]) }
                                if f.removable {
                                    Button("Move to Trash", role: .destructive) {
                                        if ProtectionScanner.remove(f) { findings.removeAll { $0 == f } }
                                    }
                                }
                            }
                            Divider()
                        }
                    }
                }
            }
            Text("Basic heuristic check, not a full antivirus. Items outside your user folder need admin rights to remove.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .nPage()
    }

    private func scan() {
        scanning = true; progress = 0
        DispatchQueue.global(qos: .userInitiated).async {
            let f = ProtectionScanner.scan { p in DispatchQueue.main.async { progress = p } }
            DispatchQueue.main.async { findings = f; scanning = false; scanned = true }
        }
    }
}

// MARK: - Menu bar

struct NMenuBarLabel: View {
    @ObservedObject var hub: Hub
    var body: some View {
        let temp = hub.hottestCPU.map { " \(Int($0.rounded()))°" } ?? ""
        HStack(spacing: 3) {
            Image(systemName: "cpu")
            Text("\(Int((hub.cpu.total * 100).rounded()))%\(temp)").monospacedDigit()
        }
    }
}

struct NMenuBarView: View {
    @ObservedObject var hub: Hub
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("TidyHack").font(.headline)
            Divider()
            row("CPU", Fmt.percent(hub.cpu.total), hub.cpu.total)
            row("Memory", Fmt.percent(hub.memory.usage), hub.memory.usage)
            row("GPU", hub.mainGPU?.utilization.map(Fmt.percent) ?? "–", hub.mainGPU?.utilization)
            Divider()
            line("CPU temperature", hub.hottestCPU.map { "\(Int($0.rounded())) °C" } ?? "–")
            line("Package power", hub.package.watts.map { String(format: "%.2f W", $0) } ?? "–")
            line("Fan", hub.fans.first.map { "\(Int($0.rpm)) RPM" } ?? "–")
            line("Network", "↓ \(Fmt.rate(hub.network.down))  ↑ \(Fmt.rate(hub.network.up))")
            line("Battery", hub.battery.present ? "\(Fmt.percent(hub.battery.level))\(hub.battery.charging ? " · charging" : "")" : "AC")
            line("Last sleep", hub.sleep.pc10.map { "PC10 \(Fmt.percent($0))" } ?? "–")
            Divider()
            HStack {
                Button("Open TidyHack") { openWindow(id: "main"); NSApp.activate(ignoringOtherApps: true) }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
        .padding(14)
        .frame(width: 300)
    }

    private func row(_ t: String, _ v: String, _ p: Double?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack { Text(t); Spacer(); Text(v).monospacedDigit() }
            ProgressView(value: p ?? 0)
        }
    }

    private func line(_ t: String, _ v: String) -> some View {
        HStack { Text(t).foregroundStyle(.secondary); Spacer(); Text(v).monospacedDigit() }.font(.callout)
    }
}
#endif
