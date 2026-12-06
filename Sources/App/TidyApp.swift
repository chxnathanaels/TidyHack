import SwiftUI
import ServiceManagement

enum Brand {
    #if TIDYHACK
    static let name = "TidyHack"
    static let logoSymbol = "wand.and.stars"
    #else
    static let name = "TidyMac"
    static let logoSymbol = "sparkles"
    #endif
}

@main
struct TidyApp: App {
    @StateObject private var hub = Hub.shared
    @AppStorage("showMenuBar") private var showMenuBar = true

    var body: some Scene {
        #if TIDYHACK
        WindowGroup(Brand.name, id: "main") {
            NativeRootView()
        }
        .commands { CommandGroup(replacing: .newItem) {} }

        MenuBarExtra(isInserted: $showMenuBar) {
            NMenuBarView(hub: hub)
        } label: {
            NMenuBarLabel(hub: hub)
        }
        .menuBarExtraStyle(.window)
        #else
        WindowGroup(Brand.name, id: "main") {
            RootView()
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .commands { CommandGroup(replacing: .newItem) {} }

        MenuBarExtra(isInserted: $showMenuBar) {
            MenuBarView(hub: hub)
        } label: {
            MenuBarLabel(hub: hub)
        }
        .menuBarExtraStyle(.window)
        #endif

        Settings {
            SettingsView()
        }
    }
}

struct SettingsView: View {
    @AppStorage("showMenuBar") private var showMenuBar = true
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            Toggle("Show in menu bar", isOn: $showMenuBar)
            Toggle("Open at login", isOn: $launchAtLogin)
                .onChange(of: launchAtLogin) { on in
                    do {
                        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                    } catch {
                        launchAtLogin = SMAppService.mainApp.status == .enabled
                    }
                }
            Text("Some cleanup and uninstall items need Full Disk Access (System Settings → Privacy & Security).")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(width: 380)
    }
}
