import Foundation

enum FinderBridgeConstants {
    static let urlScheme = "chestdock"
    static let actionHost = "finder-action"
    static let mainAppBundleIdentifier = "com.chestdock.app"
    static let extensionBundleIdentifier = "com.chestdock.app.FinderSync"

    /// Sent by FinderSync extension on startup (empty userInfo for App Sandbox compatibility)
    /// so the running host app can immediately push the latest configuration.
    static let extensionReadyNotification = Notification.Name("com.chestdock.app.finderSyncReady")

    /// Sent by host app with compact JSON string in `object` and `userInfo: nil`
    /// so sandboxed FinderSync extension can safely receive and cache it.
    static let configPushNotification = Notification.Name("com.chestdock.app.finderConfigPush")

    static let extensionCachedConfigKey = "ChestDockFinderMenuConfigJSON"
    static let maxOpenTargetCount = 50
}

enum FinderAction: Equatable {
    case newFile(templateId: String, directoryPath: String)
    case openWith(appId: String, targetPaths: [String], fallbackDirectoryPath: String?)

    func toURL() -> URL? {
        var components = URLComponents()
        components.scheme = FinderBridgeConstants.urlScheme
        components.host = FinderBridgeConstants.actionHost

        switch self {
        case let .newFile(templateId, directoryPath):
            components.queryItems = [
                URLQueryItem(name: "op", value: "new-file"),
                URLQueryItem(name: "template", value: templateId),
                URLQueryItem(name: "dir", value: directoryPath)
            ]

        case let .openWith(appId, targetPaths, fallbackDirectoryPath):
            var items: [URLQueryItem] = [
                URLQueryItem(name: "op", value: "open-with"),
                URLQueryItem(name: "app", value: appId)
            ]
            for path in targetPaths.prefix(FinderBridgeConstants.maxOpenTargetCount) {
                items.append(URLQueryItem(name: "target", value: path))
            }
            if let fallback = fallbackDirectoryPath, !fallback.isEmpty {
                items.append(URLQueryItem(name: "dir", value: fallback))
            }
            components.queryItems = items
        }

        return components.url
    }

    static func from(url: URL) -> FinderAction? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == FinderBridgeConstants.urlScheme,
              components.host?.lowercased() == FinderBridgeConstants.actionHost,
              let queryItems = components.queryItems else {
            return nil
        }

        let op = queryItems.first(where: { $0.name == "op" })?.value
        switch op {
        case "new-file":
            guard let templateId = queryItems.first(where: { $0.name == "template" })?.value,
                  !templateId.isEmpty,
                  let dirPath = queryItems.first(where: { $0.name == "dir" })?.value,
                  !dirPath.isEmpty else {
                return nil
            }
            return .newFile(templateId: templateId, directoryPath: dirPath)

        case "open-with":
            guard let appId = queryItems.first(where: { $0.name == "app" })?.value,
                  !appId.isEmpty else {
                return nil
            }
            let targets = queryItems
                .filter { $0.name == "target" }
                .compactMap(\.value)
                .filter { !$0.isEmpty }
            let fallbackDir = queryItems.first(where: { $0.name == "dir" })?.value
            guard !targets.isEmpty || (fallbackDir?.isEmpty == false) else {
                return nil
            }
            return .openWith(appId: appId, targetPaths: targets, fallbackDirectoryPath: fallbackDir)

        default:
            return nil
        }
    }
}
