import AppKit
import Foundation

enum FinderOpenWithError: LocalizedError {
    case appNotFound(String)
    case noValidTargets

    var errorDescription: String? {
        switch self {
        case let .appNotFound(name):
            return "未在本机找到应用：\(name)"
        case .noValidTargets:
            return "没有有效的打开目标路径"
        }
    }
}

struct FinderOpenWithService {
    private let fileManager: FileManager

    init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
    }

    func open(
        app: OpenWithAppItem,
        targetPaths: [String],
        fallbackDirectoryPath: String?
    ) throws {
        guard let appURL = resolveAppURL(for: app) else {
            throw FinderOpenWithError.appNotFound(app.displayName)
        }

        let resolvedURLs = resolveURLs(
            for: app.category,
            targetPaths: targetPaths,
            fallbackDirectoryPath: fallbackDirectoryPath
        )
        guard !resolvedURLs.isEmpty else {
            throw FinderOpenWithError.noValidTargets
        }

        // Alacritty does not treat folder Open Events as working directories; pass --working-directory via open(1).
        if app.bundleIdentifier == "org.alacritty", let dirURL = resolvedURLs.first {
            launchWithOpenCLI(appURL: appURL, arguments: ["--working-directory", dirURL.path])
            return
        }

        let openConfig = NSWorkspace.OpenConfiguration()
        openConfig.activates = true
        NSWorkspace.shared.open(resolvedURLs, withApplicationAt: appURL, configuration: openConfig) { _, error in
            if let error {
                NSLog("ChestDock FinderOpenWithService failed for %@: %@", app.displayName, error.localizedDescription)
            }
        }
    }

    func resolveURLs(
        for category: OpenWithAppCategory,
        targetPaths: [String],
        fallbackDirectoryPath: String?
    ) -> [URL] {
        let existingTargets = targetPaths
            .map { URL(fileURLWithPath: $0).standardizedFileURL }
            .filter { fileManager.fileExists(atPath: $0.path) }

        let fallbackDir: URL? = fallbackDirectoryPath.flatMap { path in
            let url = URL(fileURLWithPath: path).standardizedFileURL
            return fileManager.fileExists(atPath: url.path) ? url : nil
        }

        switch category {
        case .terminal:
            if let first = existingTargets.first {
                return [directoryForTerminal(from: first)]
            }
            if let fallback = fallbackDir {
                return [directoryForTerminal(from: fallback)]
            }
            return []

        case .editor, .other:
            if !existingTargets.isEmpty {
                return existingTargets
            }
            if let fallback = fallbackDir {
                return [fallback]
            }
            return []
        }
    }

    private func directoryForTerminal(from url: URL) -> URL {
        var isDir: ObjCBool = false
        let exists = fileManager.fileExists(atPath: url.path, isDirectory: &isDir)
        let isPackage = (try? url.resourceValues(forKeys: [.isPackageKey]).isPackage) ?? false
        if exists && isDir.boolValue && !isPackage {
            return url
        }
        return url.deletingLastPathComponent()
    }

    private func resolveAppURL(for app: OpenWithAppItem) -> URL? {
        if let bundleId = app.bundleIdentifier,
           let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) {
            return url
        }
        if let customPath = app.customAppPath,
           !customPath.isEmpty,
           fileManager.fileExists(atPath: customPath) {
            return URL(fileURLWithPath: customPath)
        }
        return nil
    }

    private func launchWithOpenCLI(appURL: URL, arguments: [String]) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        proc.arguments = ["-na", appURL.path, "--args"] + arguments
        try? proc.run()
    }
}
