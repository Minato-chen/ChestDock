import AppKit
import FinderSync
import UniformTypeIdentifiers

@objc(FinderSync)
final class FinderSync: FIFinderSync {
    private var menuConfig: FinderMenuConfig

    override init() {
        if let cachedJSON = UserDefaults.standard.string(forKey: FinderBridgeConstants.extensionCachedConfigKey),
           let decoded = FinderMenuConfig.decode(fromJSON: cachedJSON) {
            self.menuConfig = decoded
        } else {
            self.menuConfig = .defaultConfig
        }

        super.init()

        configureMonitoredDirectories()

        let workspaceCenter = NSWorkspace.shared.notificationCenter
        workspaceCenter.addObserver(
            self,
            selector: #selector(handleVolumesChanged(_:)),
            name: NSWorkspace.didMountNotification,
            object: nil
        )
        workspaceCenter.addObserver(
            self,
            selector: #selector(handleVolumesChanged(_:)),
            name: NSWorkspace.didUnmountNotification,
            object: nil
        )

        let distributedCenter = DistributedNotificationCenter.default()
        distributedCenter.addObserver(
            self,
            selector: #selector(handleConfigPush(_:)),
            name: FinderBridgeConstants.configPushNotification,
            object: nil,
            suspensionBehavior: .deliverImmediately
        )

        // Notify running ChestDock host app so it pushes any changes made while this extension was unloaded.
        distributedCenter.postNotificationName(
            FinderBridgeConstants.extensionReadyNotification,
            object: nil,
            userInfo: nil,
            deliverImmediately: true
        )
    }

    deinit {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
    }

    private func configureMonitoredDirectories() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        var urls: Set<URL> = [home, URL(fileURLWithPath: "/Users")]

        if let mounted = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: nil,
            options: [.skipHiddenVolumes]
        ) {
            for volume in mounted where volume.path != "/" && volume.path != "/System/Volumes/Data" {
                urls.insert(volume)
            }
        }

        FIFinderSyncController.default().directoryURLs = urls
    }

    @objc private func handleVolumesChanged(_ notification: Notification) {
        configureMonitoredDirectories()
    }

    @objc private func handleConfigPush(_ notification: Notification) {
        guard let json = notification.object as? String,
              let decoded = FinderMenuConfig.decode(fromJSON: json) else {
            return
        }
        menuConfig = decoded
        UserDefaults.standard.set(json, forKey: FinderBridgeConstants.extensionCachedConfigKey)
    }

    // MARK: - Context Menu

    override func menu(for menuKind: FIMenuKind) -> NSMenu? {
        guard menuConfig.isEnabled else { return nil }
        guard menuKind == .contextualMenuForContainer ||
              menuKind == .contextualMenuForItems ||
              menuKind == .toolbarItemMenu else {
            return nil
        }

        let controller = FIFinderSyncController.default()
        let targetedURL = controller.targetedURL()
        let selectedURLs = controller.selectedItemURLs() ?? []
        let targetDirectory = resolveDirectoryForNewFile(targetedURL: targetedURL, selectedURLs: selectedURLs)

        var topLevelItems: [NSMenuItem] = []

        if menuConfig.showNewFileMenu, let dir = targetDirectory {
            let enabledTemplates = menuConfig.templates.filter(\.isEnabled)
            if !enabledTemplates.isEmpty {
                let newFileSubmenu = NSMenu(title: "新建文件")
                for template in enabledTemplates {
                    let item = NSMenuItem(
                        title: template.displayName,
                        action: #selector(handleNewFile(_:)),
                        keyEquivalent: ""
                    )
                    item.target = self
                    item.representedObject = NewFileInvocation(templateId: template.id, directoryPath: dir.path)
                    if menuConfig.showMenuIcons {
                        item.image = fileIcon(forExtension: template.fileExtension)
                    }
                    newFileSubmenu.addItem(item)
                }

                let newFileRoot = NSMenuItem(title: "新建文件", action: nil, keyEquivalent: "")
                newFileRoot.submenu = newFileSubmenu
                if menuConfig.showMenuIcons {
                    newFileRoot.image = NSImage(systemSymbolName: "doc.badge.plus", accessibilityDescription: nil)
                }
                topLevelItems.append(newFileRoot)
            }
        }

        if menuConfig.showOpenWithMenu {
            let resolvedTargets = resolveTargetsForOpenWith(
                menuKind: menuKind,
                targetedURL: targetedURL,
                selectedURLs: selectedURLs
            )
            if !resolvedTargets.isEmpty || targetedURL != nil {
                let installedApps = menuConfig.openWithApps.compactMap { app -> (OpenWithAppItem, URL)? in
                    guard app.isEnabled, let appURL = resolveInstalledAppURL(for: app) else { return nil }
                    return (app, appURL)
                }

                if !installedApps.isEmpty {
                    let openWithSubmenu = NSMenu(title: "其他应用打开")
                    for (app, appURL) in installedApps {
                        let item = NSMenuItem(
                            title: app.displayName,
                            action: #selector(handleOpenWith(_:)),
                            keyEquivalent: ""
                        )
                        item.target = self
                        item.representedObject = OpenWithInvocation(
                            appId: app.id,
                            targetPaths: resolvedTargets.map(\.path),
                            fallbackDirectoryPath: targetedURL?.path
                        )
                        if menuConfig.showMenuIcons {
                            item.image = appIcon(at: appURL)
                        }
                        openWithSubmenu.addItem(item)
                    }

                    let openWithRoot = NSMenuItem(title: "其他应用打开", action: nil, keyEquivalent: "")
                    openWithRoot.submenu = openWithSubmenu
                    if menuConfig.showMenuIcons {
                        openWithRoot.image = NSImage(systemSymbolName: "arrow.up.forward.app", accessibilityDescription: nil)
                    }
                    topLevelItems.append(openWithRoot)
                }
            }
        }

        guard !topLevelItems.isEmpty else { return nil }

        let rootMenu = NSMenu(title: "")
        switch menuConfig.layout {
        case .flat:
            for item in topLevelItems {
                rootMenu.addItem(item)
            }

        case .grouped:
            let groupSubmenu = NSMenu(title: "ChestDock")
            for item in topLevelItems {
                groupSubmenu.addItem(item)
            }
            let groupRoot = NSMenuItem(title: "ChestDock", action: nil, keyEquivalent: "")
            if let hostAppURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: FinderBridgeConstants.mainAppBundleIdentifier) {
                groupRoot.image = appIcon(at: hostAppURL)
            } else {
                groupRoot.image = NSImage(systemSymbolName: "square.grid.2x2.fill", accessibilityDescription: nil)
            }
            groupRoot.submenu = groupSubmenu
            rootMenu.addItem(groupRoot)
        }

        return rootMenu
    }

    // MARK: - Actions

    @objc private func handleNewFile(_ sender: NSMenuItem) {
        guard let payload = sender.representedObject as? NewFileInvocation else { return }
        dispatchToHostApp(.newFile(templateId: payload.templateId, directoryPath: payload.directoryPath))
    }

    @objc private func handleOpenWith(_ sender: NSMenuItem) {
        guard let payload = sender.representedObject as? OpenWithInvocation else { return }
        dispatchToHostApp(
            .openWith(
                appId: payload.appId,
                targetPaths: payload.targetPaths,
                fallbackDirectoryPath: payload.fallbackDirectoryPath
            )
        )
    }

    private func dispatchToHostApp(_ action: FinderAction) {
        guard let actionURL = action.toURL() else { return }
        // Keep activates=false so Finder/target app focus is never stolen by ChestDock.
        let openConfig = NSWorkspace.OpenConfiguration()
        openConfig.activates = false
        NSWorkspace.shared.open(actionURL, configuration: openConfig) { _, error in
            if let error {
                NSLog("ChestDockFinderSync failed to dispatch action: %@", error.localizedDescription)
            }
        }
    }

    // MARK: - Helpers

    private func resolveDirectoryForNewFile(targetedURL: URL?, selectedURLs: [URL]) -> URL? {
        if let targeted = targetedURL {
            return targeted
        }
        if let first = selectedURLs.first {
            return first.deletingLastPathComponent()
        }
        return nil
    }

    private func resolveTargetsForOpenWith(
        menuKind: FIMenuKind,
        targetedURL: URL?,
        selectedURLs: [URL]
    ) -> [URL] {
        if menuKind == .contextualMenuForItems && !selectedURLs.isEmpty {
            return Array(selectedURLs.prefix(FinderBridgeConstants.maxOpenTargetCount))
        }
        if let targeted = targetedURL {
            return [targeted]
        }
        return Array(selectedURLs.prefix(FinderBridgeConstants.maxOpenTargetCount))
    }

    private func resolveInstalledAppURL(for app: OpenWithAppItem) -> URL? {
        if let bundleId = app.bundleIdentifier,
           let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) {
            return url
        }
        if let customPath = app.customAppPath,
           !customPath.isEmpty,
           FileManager.default.fileExists(atPath: customPath) {
            return URL(fileURLWithPath: customPath)
        }
        return nil
    }

    private func appIcon(at appURL: URL) -> NSImage? {
        guard let copy = NSWorkspace.shared.icon(forFile: appURL.path).copy() as? NSImage else {
            return nil
        }
        copy.size = NSSize(width: 16, height: 16)
        return copy
    }

    private func fileIcon(forExtension ext: String) -> NSImage? {
        let type = UTType(filenameExtension: ext) ?? .data
        guard let copy = NSWorkspace.shared.icon(for: type).copy() as? NSImage else {
            return nil
        }
        copy.size = NSSize(width: 16, height: 16)
        return copy
    }
}

private final class NewFileInvocation: NSObject {
    let templateId: String
    let directoryPath: String

    init(templateId: String, directoryPath: String) {
        self.templateId = templateId
        self.directoryPath = directoryPath
    }
}

private final class OpenWithInvocation: NSObject {
    let appId: String
    let targetPaths: [String]
    let fallbackDirectoryPath: String?

    init(appId: String, targetPaths: [String], fallbackDirectoryPath: String?) {
        self.appId = appId
        self.targetPaths = targetPaths
        self.fallbackDirectoryPath = fallbackDirectoryPath
    }
}

@_silgen_name("NSExtensionMain")
private func NSExtensionMain(
    _ argc: Int32,
    _ argv: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>
) -> Int32

@main
struct ChestDockFinderSyncMain {
    static func main() {
        _ = NSExtensionMain(CommandLine.argc, CommandLine.unsafeArgv)
    }
}
