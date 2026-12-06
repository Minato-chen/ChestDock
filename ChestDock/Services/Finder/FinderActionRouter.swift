import AppKit
import Foundation

@MainActor
final class FinderActionRouter {
    static let shared = FinderActionRouter()

    private let newFileService = FinderNewFileService()
    private let openWithService = FinderOpenWithService()

    private init() {}

    @discardableResult
    func handle(url: URL) -> Bool {
        guard let action = FinderAction.from(url: url) else {
            return false
        }

        handle(action: action)
        return true
    }

    func handle(action: FinderAction) {
        let config = FinderConfigSyncService.shared.config

        switch action {
        case let .newFile(templateId, directoryPath):
            let template = config.templates.first(where: { $0.id == templateId })
                ?? FileTemplateItem.builtInDefaults.first(where: { $0.id == templateId })
            guard let template else {
                NSLog("ChestDock FinderActionRouter: unknown template id '%@'", templateId)
                return
            }

            let dirURL = URL(fileURLWithPath: directoryPath)
            do {
                let createdURL = try newFileService.createFile(template: template, in: dirURL, revealInFinder: false)
                NSLog("ChestDock FinderActionRouter: created file at %@", createdURL.path)
            } catch {
                NSLog("ChestDock FinderActionRouter: failed to create file: %@", error.localizedDescription)
            }

        case let .openWith(appId, targetPaths, fallbackDirectoryPath):
            let app = config.openWithApps.first(where: { $0.id == appId })
                ?? OpenWithAppItem.builtInCatalog.first(where: { $0.id == appId })
            guard let app else {
                NSLog("ChestDock FinderActionRouter: unknown app id '%@'", appId)
                return
            }

            do {
                try openWithService.open(
                    app: app,
                    targetPaths: targetPaths,
                    fallbackDirectoryPath: fallbackDirectoryPath
                )
            } catch {
                NSLog("ChestDock FinderActionRouter: failed to open with %@: %@", app.displayName, error.localizedDescription)
            }
        }
    }
}
