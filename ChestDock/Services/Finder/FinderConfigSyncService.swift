import AppKit
import Foundation

@MainActor
final class FinderConfigSyncService: ObservableObject {
    static let shared = FinderConfigSyncService()

    @Published var config: FinderMenuConfig {
        didSet {
            guard !isLoading, config != oldValue else { return }
            saveConfig()
            pushConfigToExtension()
        }
    }

    private var isLoading = false
    private var readyObserver: NSObjectProtocol?

    private var appSupportDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("ChestDock", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private var configFileURL: URL {
        appSupportDirectory.appendingPathComponent("finder_menu_config.json")
    }

    var customTemplatesDirectoryURL: URL {
        let dir = appSupportDirectory.appendingPathComponent("Templates", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private init() {
        self.config = .defaultConfig
        loadConfig()
        refreshCustomTemplates(pushAfterRefresh: false)
        observeExtensionHandshake()
        pushConfigToExtension()
    }

    deinit {
        if let observer = readyObserver {
            DistributedNotificationCenter.default().removeObserver(observer)
        }
    }

    // MARK: - Persistence & Sync

    private func loadConfig() {
        isLoading = true
        defer { isLoading = false }

        if let data = try? Data(contentsOf: configFileURL),
           let decoded = try? JSONDecoder().decode(FinderMenuConfig.self, from: data) {
            self.config = mergeWithBuiltInDefaults(decoded)
        } else {
            self.config = .defaultConfig
        }
    }

    private func saveConfig() {
        guard let data = try? JSONEncoder().encode(config) else { return }
        try? data.write(to: configFileURL, options: .atomic)
    }

    private func mergeWithBuiltInDefaults(_ loaded: FinderMenuConfig) -> FinderMenuConfig {
        var merged = loaded

        let existingTemplateIds = Set(merged.templates.map(\.id))
        for builtIn in FileTemplateItem.builtInDefaults where !existingTemplateIds.contains(builtIn.id) {
            merged.templates.append(builtIn)
        }

        let existingAppIds = Set(merged.openWithApps.map(\.id))
        for builtIn in OpenWithAppItem.builtInCatalog where !existingAppIds.contains(builtIn.id) {
            merged.openWithApps.append(builtIn)
        }

        return merged
    }

    private func observeExtensionHandshake() {
        readyObserver = DistributedNotificationCenter.default().addObserver(
            forName: FinderBridgeConstants.extensionReadyNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.pushConfigToExtension()
            }
        }
    }

    func pushConfigToExtension() {
        guard let json = config.encodeToJSON() else { return }
        // Sandboxed FinderSync extensions cannot receive DistributedNotification userInfo;
        // passing the compact JSON via `object` with `userInfo: nil` is sandbox-compatible.
        DistributedNotificationCenter.default().postNotificationName(
            FinderBridgeConstants.configPushNotification,
            object: json,
            userInfo: nil,
            deliverImmediately: true
        )
    }

    // MARK: - Custom Templates

    func refreshCustomTemplates(pushAfterRefresh: Bool = true) {
        let dir = customTemplatesDirectoryURL
        let fm = FileManager.default
        let files = (try? fm.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.isRegularFileKey, .isPackageKey],
            options: [.skipsHiddenFiles]
        )) ?? []

        let validFiles = files.filter { url in
            let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isPackageKey])
            return values?.isRegularFile == true || values?.isPackage == true
        }.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }

        let existingById = Dictionary(uniqueKeysWithValues: config.templates.map { ($0.id, $0) })
        let validCustomIds = Set(validFiles.map { "custom:\($0.lastPathComponent)" })

        // Keep built-in templates and still-existing custom templates in their current order.
        var updatedTemplates = config.templates.filter { item in
            item.isBuiltIn || validCustomIds.contains(item.id)
        }

        for fileURL in validFiles {
            let fileName = fileURL.lastPathComponent
            let customId = "custom:\(fileName)"
            let ext = fileURL.pathExtension
            let stem = fileURL.deletingPathExtension().lastPathComponent
            let display = stem.isEmpty ? fileName : stem

            if let idx = updatedTemplates.firstIndex(where: { $0.id == customId }) {
                updatedTemplates[idx].customTemplatePath = fileURL.path
                updatedTemplates[idx].fileExtension = ext
                updatedTemplates[idx].displayName = display
            } else {
                let previouslyEnabled = existingById[customId]?.isEnabled ?? true
                updatedTemplates.append(
                    FileTemplateItem(
                        id: customId,
                        displayName: display,
                        fileExtension: ext,
                        bundledTemplateName: nil,
                        customTemplatePath: fileURL.path,
                        isEnabled: previouslyEnabled,
                        isBuiltIn: false
                    )
                )
            }
        }

        if updatedTemplates != config.templates {
            if pushAfterRefresh {
                config.templates = updatedTemplates
            } else {
                isLoading = true
                config.templates = updatedTemplates
                isLoading = false
                saveConfig()
            }
        }
    }

    func openCustomTemplatesFolder() {
        NSWorkspace.shared.activateFileViewerSelecting([customTemplatesDirectoryURL])
    }

    // MARK: - Open-With App Management

    func resolveInstalledAppURL(for app: OpenWithAppItem) -> URL? {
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

    func isAppInstalled(_ app: OpenWithAppItem) -> Bool {
        resolveInstalledAppURL(for: app) != nil
    }

    @discardableResult
    func addCustomApp(at appURL: URL) -> Bool {
        let standardized = appURL.standardizedFileURL
        guard standardized.pathExtension.lowercased() == "app",
              FileManager.default.fileExists(atPath: standardized.path) else {
            return false
        }

        let bundle = Bundle(url: standardized)
        let bundleId = bundle?.bundleIdentifier
        let rawName = (bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? standardized.deletingPathExtension().lastPathComponent
        let displayName = rawName.trimmingCharacters(in: .whitespacesAndNewlines)

        let id = bundleId ?? "custom:\(standardized.path)"
        if let existingIdx = config.openWithApps.firstIndex(where: { $0.id == id || $0.bundleIdentifier == bundleId && bundleId != nil }) {
            config.openWithApps[existingIdx].isEnabled = true
            config.openWithApps[existingIdx].customAppPath = standardized.path
            return true
        }

        let lowerName = displayName.lowercased()
        let lowerId = (bundleId ?? "").lowercased()
        let category: OpenWithAppCategory
        if lowerName.contains("term") || lowerName.contains("shell") || lowerId.contains("term") || lowerId.contains("ghostty") || lowerId.contains("warp") || lowerId.contains("kitty") || lowerId.contains("alacritty") {
            category = .terminal
        } else {
            category = .editor
        }

        let newItem = OpenWithAppItem(
            id: id,
            displayName: displayName.isEmpty ? standardized.deletingPathExtension().lastPathComponent : displayName,
            bundleIdentifier: bundleId,
            customAppPath: standardized.path,
            category: category,
            isEnabled: true,
            isBuiltIn: false
        )
        config.openWithApps.append(newItem)
        return true
    }

    func removeCustomApp(id: String) {
        config.openWithApps.removeAll { $0.id == id && !$0.isBuiltIn }
    }

    func moveTemplates(fromOffsets source: IndexSet, toOffset destination: Int) {
        config.templates.move(fromOffsets: source, toOffset: destination)
    }

    func moveOpenWithApps(fromOffsets source: IndexSet, toOffset destination: Int) {
        config.openWithApps.move(fromOffsets: source, toOffset: destination)
    }

    func resetToDefaults() {
        config = .defaultConfig
        refreshCustomTemplates(pushAfterRefresh: true)
    }
}
