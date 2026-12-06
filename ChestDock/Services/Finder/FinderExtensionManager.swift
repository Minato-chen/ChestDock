import AppKit
import Foundation

@MainActor
final class FinderExtensionManager: ObservableObject {
    static let shared = FinderExtensionManager()

    @Published private(set) var isRegistered: Bool = false
    @Published private(set) var isChecking: Bool = false
    @Published private(set) var statusMessage: String = "正在检测扩展状态..."

    private let extensionIdentifier = FinderBridgeConstants.extensionBundleIdentifier

    private init() {
        checkStatus()
    }

    func checkStatus() {
        isChecking = true
        let extId = extensionIdentifier

        Task.detached(priority: .utility) {
            let output = Self.runProcess("/usr/bin/pluginkit", arguments: ["-m", "-v", "-i", extId])
            let isActive = output.contains("+") && output.contains(extId)
            let isFound = output.contains(extId)

            await MainActor.run {
                let manager = FinderExtensionManager.shared
                manager.isRegistered = isActive
                if isActive {
                    manager.statusMessage = "已就绪并在访达中启用"
                } else if isFound {
                    manager.statusMessage = "已注册但未勾选启用，请点击「启用并刷新访达」或前往系统设置开启"
                } else {
                    manager.statusMessage = "尚未在系统中注册，请点击「启用并刷新访达」"
                }
                manager.isChecking = false
            }
        }
    }

    func repairAndRegister() {
        guard !isChecking else { return }
        isChecking = true
        statusMessage = "正在注册访达扩展并刷新访达..."

        let extId = extensionIdentifier
        let candidateAppexPaths = [
            Bundle.main.bundleURL.appendingPathComponent("Contents/PlugIns/ChestDockFinderSync.appex").path,
            "/Applications/ChestDock.app/Contents/PlugIns/ChestDockFinderSync.appex"
        ]

        Task.detached(priority: .userInitiated) {
            guard let appexPath = candidateAppexPaths.first(where: { FileManager.default.fileExists(atPath: $0) }) else {
                await MainActor.run {
                    let manager = FinderExtensionManager.shared
                    manager.statusMessage = "未找到 ChestDockFinderSync.appex，请确认应用完整打包"
                    manager.isChecking = false
                }
                return
            }

            let parentAppPath = URL(fileURLWithPath: appexPath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .path

            let lsregister = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
            if FileManager.default.fileExists(atPath: lsregister) {
                _ = Self.runProcess(lsregister, arguments: ["-f", "-R", "-trusted", parentAppPath])
            }

            _ = Self.runProcess("/usr/bin/pluginkit", arguments: ["-a", appexPath])
            _ = Self.runProcess("/usr/bin/pluginkit", arguments: ["-e", "use", "-i", extId])
            _ = Self.runProcess("/usr/bin/killall", arguments: ["Finder"])

            try? await Task.sleep(nanoseconds: 700_000_000)

            await MainActor.run {
                FinderConfigSyncService.shared.pushConfigToExtension()
                FinderExtensionManager.shared.checkStatus()
            }
        }
    }

    func openSystemSettingsExtensions() {
        let urls = [
            "x-apple.systempreferences:com.apple.LoginItems-Settings.extension",
            "x-apple.systempreferences:com.apple.ExtensionsPreferences"
        ]
        for raw in urls {
            if let url = URL(string: raw), NSWorkspace.shared.open(url) {
                return
            }
        }
    }

    private nonisolated static func runProcess(_ launchPath: String, arguments: [String]) -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launchPath)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return ""
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return String(data: data, encoding: .utf8) ?? ""
    }
}
