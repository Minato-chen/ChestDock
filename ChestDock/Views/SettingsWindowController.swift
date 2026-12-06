import AppKit
import SwiftUI

enum SettingsTab: Hashable {
    case general
    case categories
    case layout
    case shortcuts
    case finder
    case extensions
    case about
}

@MainActor
final class SettingsNavigationState: ObservableObject {
    static let shared = SettingsNavigationState()
    @Published var selectedTab: SettingsTab = .general
    private init() {}
}

@MainActor
final class SettingsWindowController {
    static let shared = SettingsWindowController()

    private var window: NSWindow?

    private init() {}

    func showSettings(tab: SettingsTab? = nil) {
        if let tab {
            SettingsNavigationState.shared.selectedTab = tab
        }

        // Unconditionally hide the floating bubble immediately so it never covers the Settings window
        BubblePanelController.shared.hide(forceEvenIfPinned: true)

        if let existing = window {
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let contentView = SettingsView(store: ChestStore.shared)
        let hostingController = NSHostingController(rootView: contentView)

        let newWindow = NSWindow(contentViewController: hostingController)
        newWindow.title = "ChestDock 设置"
        newWindow.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        newWindow.setContentSize(NSSize(width: 700, height: 520))
        newWindow.minSize = NSSize(width: 640, height: 460)
        newWindow.center()
        newWindow.isReleasedWhenClosed = false

        // Listen for when settings window becomes key to ensure bubble is retracted
        NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification,
            object: newWindow,
            queue: .main
        ) { _ in
            Task { @MainActor in
                if !BubblePanelController.shared.layoutState.isPinned {
                    BubblePanelController.shared.hide()
                }
            }
        }

        self.window = newWindow
        NSApp.activate(ignoringOtherApps: true)
        newWindow.makeKeyAndOrderFront(nil)
    }
}
