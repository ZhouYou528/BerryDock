import SwiftUI
import AppKit

final class BerryDockAppDelegate: NSObject, NSApplicationDelegate {
    var onTerminate: (() -> Void)?

    func applicationWillTerminate(_ notification: Notification) {
        onTerminate?()
        SSHService.closeAllControlMasters()
    }
}

@main
struct BerryDockApp: App {
    @NSApplicationDelegateAdaptor(BerryDockAppDelegate.self) var appDelegate
    @StateObject private var state = AppState()

    init() {
        NSApplication.shared.setActivationPolicy(.regular)
    }

    var body: some Scene {
        WindowGroup(state.tr("BerryDock — BlackBerry 10 设备管理器", "BerryDock — BlackBerry 10 Device Manager")) {
            ContentView()
                .environmentObject(state)
                .onAppear {
                    let session = state.terminalSession
                    appDelegate.onTerminate = {
                        Task { @MainActor in
                            session.stop()
                        }
                    }
                    state.updateWindowTitles()
                }
        }
        .defaultSize(width: 1120, height: 720)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(replacing: .appSettings) {
                Button(state.tr("设置...", "Settings...")) {
                    state.selectedTab = .settings
                }
                .keyboardShortcut(",", modifiers: .command)
            }
        }
    }
}
