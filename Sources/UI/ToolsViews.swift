import SwiftUI
import AppKit

// MARK: - Cleanup

struct CleanupView: View {
    @State private var targets: [CleanupTarget] = []
    @State private var selected: Set<CleanupTarget.Kind> = [.caches, .logs, .xcode]
    @State private var scanning = false
    @State private var freed: Double?
    @State private var confetti = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: "Cleanup", symbol: "sparkles", gradient: Tidy.candy)
            HStack(alignment: .center, spacing: 30) {
                BlobButton(title: targets.isEmpty ? "Scan" : "Clean", symbol: targets.isEmpty ? "magnifyingglass" : "sparkles", busy: scanning) {
                    targets.isEmpty ? scan() : clean()
                }
                VStack(alignment: .leading, spacing: 6) {
                    if let f = freed {
                        Text("Freed \(Fmt.bytes(f)) ✨").font(.system(size: 30, weight: .heavy, design: .rounded))
                    } else if !targets.isEmpty {
                        Text(Fmt.bytes(selectedSize)).font(.system(size: 40, weight: .heavy, design: .rounded))
                        Text("ready to clean").opacity(0.7)
                    } else {
                        Text("Let's tidy up").font(.system(size: 30, weight: .heavy, design: .rounded))
                        Text("Caches, logs, old installers").opacity(0.7)
                    }
                }
                .foregroundStyle(.white)
                Spacer()
            }
            .overlay(ConfettiView(active: $confetti))
            if !targets.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: 16)], spacing: 16) {
                    ForEach(targets) { t in
                        let on = selected.contains(t.kind)
                        Card {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    IconBadge(symbol: t.icon, gradient: on ? Tidy.warm : LinearGradient(colors: [.gray.opacity(0.5)], startPoint: .top, endPoint: .bottom))
                                    Spacer()
                                    Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 20))
                                        .foregroundStyle(on ? Tidy.pink : .white.opacity(0.5))
                                }
                                Text(Fmt.bytes(t.size)).font(.system(size: 22, weight: .heavy, design: .rounded))
                                Text(t.kind.rawValue).font(.system(size: 12, weight: .semibold, design: .rounded)).opacity(0.65)
                            }
                            .foregroundStyle(.white)
                        }
                        .frame(height: 140)
                        .onTapGesture {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                                if on { selected.remove(t.kind) } else { selected.insert(t.kind) }
                            }
                        }
                    }
                }
            }
        }
    }

    private var selectedSize: Double { targets.filter { selected.contains($0.kind) }.reduce(0) { $0 + $1.size } }

    private func scan() {
        scanning = true
        freed = nil
        DispatchQueue.global(qos: .userInitiated).async {
            let t = Cleaner.scan()
            DispatchQueue.main.async { withAnimation(.spring()) { targets = t; scanning = false } }
        }
    }

    private func clean() {
        let chosen = targets.filter { selected.contains($0.kind) }
        scanning = true
        DispatchQueue.global(qos: .userInitiated).async {
            let total = chosen.reduce(0.0) { $0 + Cleaner.clean($1) }
            DispatchQueue.main.async {
                withAnimation(.spring()) { freed = total; targets = []; scanning = false }
                confetti = true
            }
        }
    }
}

/// A short burst of colorful dots.
struct ConfettiView: View {
    @Binding var active: Bool
    @State private var start = Date()

    var body: some View {
        Group {
            if active { burst }
        }
        .allowsHitTesting(false)
        .onChange(of: active) { on in if on { start = Date() } }
    }

    private var burst: some View {
        TimelineView(.animation) { tl in
            Canvas { ctx, size in
                let t = tl.date.timeIntervalSince(start)
                if t > 2.2 { DispatchQueue.main.async { active = false }; return }
                let colors: [Color] = [Tidy.orange, Tidy.pink, Tidy.lilac, Tidy.cyan, Tidy.mint]
                for i in 0..<70 {
                    let seed = Double(i)
                    let angle = seed * 2.4
                    let speed = 120 + (seed.truncatingRemainder(dividingBy: 7)) * 30
                    let x = 60 + cos(angle) * speed * t
                    let y = 60 + sin(angle) * speed * t + 160 * t * t
                    let r = CGRect(x: x, y: y, width: 7, height: 7)
                    ctx.opacity = max(0, 1 - t / 2.2)
                    ctx.fill(Path(ellipseIn: r), with: .color(colors[i % colors.count]))
                }
            }
        }
    }
}

// MARK: - Uninstaller

struct UninstallerView: View {
    @State private var apps: [InstalledApp] = []
    @State private var search = ""
    @State private var selected: InstalledApp?
    @State private var leftovers: [Leftover] = []
    @State private var appSize: Double = 0
    @State private var message: String?
    @State private var hideApple = true

    private var shown: [InstalledApp] {
        apps.filter { (!hideApple || !$0.isApple) && (search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: "Apps", symbol: "xmark.bin.fill", gradient: Tidy.candy)
            HStack(spacing: 12) {
                HStack {
                    Image(systemName: "magnifyingglass").opacity(0.6)
                    TextField("Search", text: $search).textFieldStyle(.plain)
                }
                .padding(10)
                .background(Capsule().fill(.white.opacity(0.12)))
                .foregroundStyle(.white)
                Toggle("Hide Apple apps", isOn: $hideApple).toggleStyle(.switch).foregroundStyle(.white)
            }
            HStack(alignment: .top, spacing: 16) {
                Card(padding: 10) {
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(shown) { a in
                                HStack(spacing: 10) {
                                    Image(nsImage: a.icon).resizable().frame(width: 32, height: 32)
                                    Text(a.name).font(.system(size: 14, weight: .semibold, design: .rounded)).lineLimit(1)
                                    Spacer()
                                }
                                .foregroundStyle(.white)
                                .padding(8)
                                .background(RoundedRectangle(cornerRadius: 12).fill(selected == a ? AnyShapeStyle(Tidy.candy) : AnyShapeStyle(Color.clear)))
                                .contentShape(Rectangle())
                                .onTapGesture { pick(a) }
                            }
                        }
                    }
                }
                .frame(width: 300, height: 480)
                Card {
                    if let a = selected {
                        VStack(spacing: 14) {
                            Image(nsImage: a.icon).resizable().frame(width: 96, height: 96)
                                .shadow(color: Tidy.pink.opacity(0.5), radius: 14)
                            Text(a.name).font(.system(size: 22, weight: .heavy, design: .rounded))
                            Text("\(Fmt.bytes(appSize)) app · \(Fmt.bytes(leftovers.reduce(0) { $0 + $1.size })) leftovers")
                                .opacity(0.7)
                            BubblePack(items: leftovers.enumerated().map { i, l in
                                BubbleItem(id: l.id, label: l.url.deletingLastPathComponent().lastPathComponent,
                                           detail: Fmt.bytes(l.size), value: max(l.size, 4096),
                                           color: [Tidy.pink, Tidy.orange, Tidy.lilac, Tidy.cyan][i % 4])
                            }) { b in NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: b.id)]) }
                            .frame(height: 200)
                            if a.isApple {
                                Text("Apple apps are part of macOS").opacity(0.7)
                            } else {
                                ChipButton(title: "Uninstall", symbol: "trash.fill", gradient: Tidy.warm) { uninstall(a) }
                            }
                            if let m = message { Text(m).font(.system(size: 12, design: .rounded)).opacity(0.8) }
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                    } else {
                        VStack(spacing: 10) {
                            Image(systemName: "hand.point.left.fill").font(.system(size: 40)).foregroundStyle(Tidy.warm)
                            Text("Pick an app").font(.system(size: 18, weight: .bold, design: .rounded)).foregroundStyle(.white)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(height: 480)
            }
        }
        .onAppear { if apps.isEmpty { load() } }
    }

    private func load() {
        DispatchQueue.global(qos: .userInitiated).async {
            let a = Uninstaller.installedApps()
            DispatchQueue.main.async { apps = a }
        }
    }

    private func pick(_ a: InstalledApp) {
        selected = a
        leftovers = []
        appSize = 0
        message = nil
        DispatchQueue.global(qos: .userInitiated).async {
            let l = Uninstaller.leftovers(for: a)
            let s = FolderSize.of(a.url)
            DispatchQueue.main.async {
                guard selected == a else { return }
                withAnimation(.spring()) { leftovers = l; appSize = s }
            }
        }
    }

    private func uninstall(_ a: InstalledApp) {
        let failed = Uninstaller.uninstall(a, leftovers: leftovers)
        if failed.isEmpty {
            message = "Moved to Trash 🗑️"
            withAnimation(.spring()) { apps.removeAll { $0 == a }; selected = nil }
        } else {
            message = "Couldn't move \(failed.count) item(s). Check permissions (Full Disk Access) or remove from Finder."
        }
    }
}

// MARK: - Protection

struct ProtectionView: View {
    @State private var findings: [Finding] = []
    @State private var scanning = false
    @State private var progress = 0.0
    @State private var scanned = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: "Protection", symbol: "hand.raised.fill", gradient: Tidy.fresh)
            HStack(spacing: 30) {
                ZStack {
                    if scanning { Ring(value: progress, gradient: [Tidy.mint, Tidy.cyan, Tidy.lilac], lineWidth: 10).frame(width: 140, height: 140) }
                    BlobButton(title: scanning ? "Scanning" : "Scan", symbol: "shield.lefthalf.filled", busy: scanning) { scan() }
                }
                VStack(alignment: .leading, spacing: 6) {
                    if scanned {
                        let threats = findings.filter { $0.severity == .threat }.count
                        Text(threats == 0 ? "All clear 🎉" : "\(threats) threat\(threats == 1 ? "" : "s") found")
                            .font(.system(size: 32, weight: .heavy, design: .rounded))
                        Text("\(findings.count) item\(findings.count == 1 ? "" : "s") to review").opacity(0.7)
                    } else {
                        Text("Quick safety check").font(.system(size: 30, weight: .heavy, design: .rounded))
                        Text("Login items, apps, known adware").opacity(0.7)
                    }
                }
                .foregroundStyle(.white)
                Spacer()
            }
            if scanned && !findings.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: 16)], spacing: 16) {
                    ForEach(findings) { f in
                        Card {
                            HStack(alignment: .top, spacing: 12) {
                                IconBadge(symbol: icon(f.severity), gradient: grad(f.severity))
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(f.title).font(.system(size: 14, weight: .heavy, design: .rounded)).lineLimit(1)
                                    Text(f.reason).font(.system(size: 12, design: .rounded)).opacity(0.75)
                                    HStack {
                                        ChipButton(title: "Show", symbol: "eye.fill", gradient: Tidy.cool) {
                                            NSWorkspace.shared.activateFileViewerSelecting([f.url])
                                        }
                                        if f.removable {
                                            ChipButton(title: "Remove", symbol: "trash.fill", gradient: Tidy.warm) {
                                                if ProtectionScanner.remove(f) { withAnimation { findings.removeAll { $0 == f } } }
                                            }
                                        }
                                    }
                                    .padding(.top, 4)
                                }
                                .foregroundStyle(.white)
                            }
                        }
                        .frame(height: 130)
                    }
                }
            }
            Text("Basic heuristic check, not a full antivirus. Items outside your user folder need admin rights to remove.")
                .font(.system(size: 11, design: .rounded)).foregroundStyle(.white.opacity(0.5))
        }
    }

    private func icon(_ s: Finding.Severity) -> String {
        switch s { case .threat: return "ladybug.fill"; case .warning: return "exclamationmark.triangle.fill"; case .info: return "info.circle.fill" }
    }
    private func grad(_ s: Finding.Severity) -> LinearGradient {
        switch s { case .threat: return Tidy.warm; case .warning: return Tidy.candy; case .info: return Tidy.cool }
    }

    private func scan() {
        guard !scanning else { return }
        scanning = true
        progress = 0
        DispatchQueue.global(qos: .userInitiated).async {
            let f = ProtectionScanner.scan { p in DispatchQueue.main.async { progress = p } }
            DispatchQueue.main.async { withAnimation(.spring()) { findings = f; scanning = false; scanned = true } }
        }
    }
}
