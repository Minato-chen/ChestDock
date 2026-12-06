import AppKit
import CryptoKit
import Foundation

struct ReleaseAssetInfo: Equatable {
    let name: String
    let downloadURL: URL
    let size: Int64
    let sha256Digest: String?
}

struct ReleaseUpdateInfo: Equatable {
    let version: String
    let releaseNotes: String
    let htmlURL: URL
    let dmgAsset: ReleaseAssetInfo?
}

enum UpdateState: Equatable {
    case idle
    case checking
    case upToDate(version: String)
    case updateAvailable(ReleaseUpdateInfo)
    case downloading(info: ReleaseUpdateInfo, progress: Double, receivedBytes: Int64, totalBytes: Int64)
    case installing(info: ReleaseUpdateInfo, stage: String)
    case failed(message: String, fallbackURL: URL?)
}

enum SelfUpdateError: LocalizedError {
    case noDownloadableAsset
    case httpError(Int)
    case checksumMismatch(expected: String, actual: String)
    case mountFailed(String)
    case appBundleNotFoundInDMG
    case bundleIdentifierMismatch(String?)
    case targetNotWritable(String)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .noDownloadableAsset:
            return "该版本未提供 .dmg 安装包，请前往 GitHub 手动下载。"
        case let .httpError(code):
            return "下载失败（HTTP \(code)）。"
        case .checksumMismatch:
            return "安装包 SHA-256 校验未通过，已中止安装以确保安全。"
        case let .mountFailed(detail):
            return "无法挂载更新镜像：\(detail)"
        case .appBundleNotFoundInDMG:
            return "更新镜像中未找到 ChestDock.app。"
        case let .bundleIdentifierMismatch(actual):
            return "安装包标识校验失败（实际为 \(actual ?? "未知")），已取消替换。"
        case let .targetNotWritable(path):
            return "当前应用目录不可写（\(path)），请将 ChestDock 移至「应用程序」目录后重试，或手动下载 DMG 安装。"
        case .cancelled:
            return "已取消下载。"
        }
    }
}

@MainActor
final class UpdateChecker: ObservableObject {
    static let shared = UpdateChecker()

    @Published var state: UpdateState = .idle
    @Published var isChecking: Bool = false
    @Published var latestVersion: String?
    @Published var hasUpdate: Bool = false
    @Published var releaseNotes: String?
    @Published var releaseURL: URL?
    @Published var checkMessage: String?

    let repoOwner = "Minato-chen"
    let repoName = "ChestDock"

    private var activeDownloadTask: URLSessionDownloadTask?
    private var activeDownloadDelegate: DownloadProgressDelegate?
    private var activeDownloadSession: URLSession?
    private var activeTempDirectory: URL?

    var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    }

    var repoWebURL: URL {
        URL(string: "https://github.com/\(repoOwner)/\(repoName)")!
    }

    var releasesWebURL: URL {
        URL(string: "https://github.com/\(repoOwner)/\(repoName)/releases")!
    }

    var availableRelease: ReleaseUpdateInfo? {
        switch state {
        case let .updateAvailable(info),
             let .downloading(info, _, _, _),
             let .installing(info, _):
            return info
        default:
            return nil
        }
    }

    var isBusy: Bool {
        switch state {
        case .checking, .downloading, .installing:
            return true
        default:
            return false
        }
    }

    private init() {}

    // MARK: - Check Latest Release

    func checkForUpdates(isUserInitiated: Bool = false) {
        guard !isBusy else { return }
        isChecking = true
        checkMessage = nil
        state = .checking

        let apiURL = URL(string: "https://api.github.com/repos/\(repoOwner)/\(repoName)/releases/latest")!
        var request = URLRequest(url: apiURL)
        request.setValue("application/vnd.github.v3+json", forHTTPHeaderField: "Accept")
        request.setValue("ChestDock-App", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15

        Task {
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                guard let httpResponse = response as? HTTPURLResponse else {
                    self.finishCheckError("无法连接到 GitHub 服务器", isUserInitiated: isUserInitiated)
                    return
                }

                if httpResponse.statusCode == 404 {
                    self.finishCheckError("暂无已发布的版本", isUserInitiated: isUserInitiated)
                    return
                }

                guard httpResponse.statusCode == 200 else {
                    self.finishCheckError("检查失败 (HTTP \(httpResponse.statusCode))", isUserInitiated: isUserInitiated)
                    return
                }

                let release = try JSONDecoder().decode(GitHubReleaseDTO.self, from: data)
                let info = Self.parseReleaseDTO(release, fallbackReleasesURL: self.releasesWebURL)

                self.latestVersion = info.version
                self.releaseNotes = info.releaseNotes
                self.releaseURL = info.htmlURL

                let isNewer = Self.compareVersions(info.version, self.currentVersion) > 0
                self.hasUpdate = isNewer
                self.isChecking = false

                if isNewer {
                    self.checkMessage = "发现新版本 v\(info.version)"
                    self.state = .updateAvailable(info)
                    if isUserInitiated {
                        self.presentUpdateAlert(for: info)
                    }
                } else {
                    self.checkMessage = "当前已是最新版本 (v\(self.currentVersion))"
                    self.state = .upToDate(version: self.currentVersion)
                }
            } catch {
                self.finishCheckError("检查更新失败: \(error.localizedDescription)", isUserInitiated: isUserInitiated)
            }
        }
    }

    // MARK: - In-App Download & Install

    func downloadAndInstall(_ info: ReleaseUpdateInfo) {
        guard activeDownloadTask == nil else { return }
        guard let asset = info.dmgAsset else {
            state = .failed(message: SelfUpdateError.noDownloadableAsset.localizedDescription, fallbackURL: info.htmlURL)
            checkMessage = SelfUpdateError.noDownloadableAsset.localizedDescription
            return
        }

        // Verify writable install target before spending bandwidth downloading.
        let targetAppURL = resolvedInstallTargetURL()
        let parentDir = targetAppURL.deletingLastPathComponent()
        guard FileManager.default.isWritableFile(atPath: parentDir.path) else {
            let err = SelfUpdateError.targetNotWritable(parentDir.path)
            state = .failed(message: err.localizedDescription, fallbackURL: info.htmlURL)
            checkMessage = err.localizedDescription
            return
        }

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ChestDock-Update-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        } catch {
            state = .failed(message: "无法创建临时下载目录：\(error.localizedDescription)", fallbackURL: info.htmlURL)
            return
        }
        activeTempDirectory = tempDir

        let expectedTotal = max(asset.size, 0)
        state = .downloading(info: info, progress: 0, receivedBytes: 0, totalBytes: expectedTotal)
        checkMessage = "正在下载 ChestDock v\(info.version)..."

        let destinationDMG = tempDir.appendingPathComponent(asset.name)

        let delegate = DownloadProgressDelegate(
            destinationURL: destinationDMG,
            expectedTotalBytes: expectedTotal,
            onProgress: { [weak self] written, total in
                Task { @MainActor in
                    guard let self else { return }
                    let effectiveTotal = total > 0 ? total : expectedTotal
                    let progress = effectiveTotal > 0 ? min(1.0, max(0.0, Double(written) / Double(effectiveTotal))) : 0
                    self.state = .downloading(
                        info: info,
                        progress: progress,
                        receivedBytes: written,
                        totalBytes: effectiveTotal
                    )
                }
            },
            onCompletion: { [weak self] result in
                Task { @MainActor in
                    self?.handleDownloadCompletion(result: result, info: info, asset: asset, tempDir: tempDir, targetAppURL: targetAppURL)
                }
            }
        )

        let sessionConfig = URLSessionConfiguration.ephemeral
        sessionConfig.timeoutIntervalForRequest = 30
        sessionConfig.timeoutIntervalForResource = 600
        let session = URLSession(configuration: sessionConfig, delegate: delegate, delegateQueue: nil)

        var request = URLRequest(url: asset.downloadURL)
        request.setValue("ChestDock-App", forHTTPHeaderField: "User-Agent")

        let task = session.downloadTask(with: request)
        self.activeDownloadDelegate = delegate
        self.activeDownloadSession = session
        self.activeDownloadTask = task
        task.resume()
    }

    func cancelDownload() {
        activeDownloadTask?.cancel()
        cleanupActiveDownloadSession()
        if let dir = activeTempDirectory {
            try? FileManager.default.removeItem(at: dir)
            activeTempDirectory = nil
        }
        if let info = availableRelease {
            state = .updateAvailable(info)
            checkMessage = "已取消下载，可随时重试"
        } else {
            state = .idle
        }
    }

    private func cleanupActiveDownloadSession() {
        activeDownloadTask = nil
        activeDownloadSession?.invalidateAndCancel()
        activeDownloadSession = nil
        activeDownloadDelegate = nil
    }

    private func handleDownloadCompletion(
        result: Result<URL, Error>,
        info: ReleaseUpdateInfo,
        asset: ReleaseAssetInfo,
        tempDir: URL,
        targetAppURL: URL
    ) {
        cleanupActiveDownloadSession()

        switch result {
        case let .failure(error):
            try? FileManager.default.removeItem(at: tempDir)
            activeTempDirectory = nil
            if let nsErr = error as NSError?, nsErr.domain == NSURLErrorDomain, nsErr.code == NSURLErrorCancelled {
                state = .updateAvailable(info)
                checkMessage = SelfUpdateError.cancelled.localizedDescription
                return
            }
            state = .failed(message: "下载失败：\(error.localizedDescription)", fallbackURL: info.htmlURL)
            checkMessage = "下载失败：\(error.localizedDescription)"

        case let .success(dmgURL):
            installDownloadedDMG(
                dmgURL: dmgURL,
                info: info,
                expectedSHA256: asset.sha256Digest,
                tempDir: tempDir,
                targetAppURL: targetAppURL
            )
        }
    }

    private func installDownloadedDMG(
        dmgURL: URL,
        info: ReleaseUpdateInfo,
        expectedSHA256: String?,
        tempDir: URL,
        targetAppURL: URL
    ) {
        state = .installing(info: info, stage: "正在校验安装包完整性...")
        checkMessage = "正在校验并准备安装 v\(info.version)..."

        let expectedBundleId = Bundle.main.bundleIdentifier ?? FinderBridgeConstants.mainAppBundleIdentifier
        let currentPID = ProcessInfo.processInfo.processIdentifier

        Task.detached(priority: .userInitiated) {
            do {
                // 1. Verify SHA-256 digest if provided by GitHub Releases API
                if let expected = expectedSHA256, !expected.isEmpty {
                    let actual = try Self.sha256Hex(of: dmgURL)
                    guard actual.caseInsensitiveCompare(expected) == .orderedSame else {
                        throw SelfUpdateError.checksumMismatch(expected: expected, actual: actual)
                    }
                }

                // 2. Mount DMG silently (read-only, no Finder window) and parse exact mount point
                await MainActor.run {
                    UpdateChecker.shared.state = .installing(info: info, stage: "正在解压安装包...")
                }
                let mountPoint = try Self.mountDMG(at: dmgURL)
                defer {
                    Self.detachDMG(mountPoint: mountPoint)
                }

                // 3. Locate & validate ChestDock.app inside mounted volume
                guard let mountedAppURL = Self.findAppBundle(in: mountPoint) else {
                    throw SelfUpdateError.appBundleNotFoundInDMG
                }

                let mountedBundle = Bundle(url: mountedAppURL)
                let mountedId = mountedBundle?.bundleIdentifier
                guard mountedId == expectedBundleId else {
                    throw SelfUpdateError.bundleIdentifierMismatch(mountedId)
                }

                // 4. Stage ChestDock.app locally before detaching DMG or touching existing app
                let stagingDir = tempDir.appendingPathComponent("staging", isDirectory: true)
                try FileManager.default.createDirectory(at: stagingDir, withIntermediateDirectories: true)
                let stagedAppURL = stagingDir.appendingPathComponent("ChestDock.app", isDirectory: true)
                try FileManager.default.copyItem(at: mountedAppURL, to: stagedAppURL)

                // Remove quarantine attribute so ad-hoc relaunch is never blocked by Gatekeeper
                _ = Self.runCommand("/usr/bin/xattr", arguments: ["-dr", "com.apple.quarantine", stagedAppURL.path])

                // 5. Detach DMG now (defer also guards early error paths)
                Self.detachDMG(mountPoint: mountPoint)

                // 6. Launch detached swap-and-relaunch script, then terminate current instance
                await MainActor.run {
                    UpdateChecker.shared.state = .installing(info: info, stage: "正在安装更新并重启 ChestDock...")
                    UpdateChecker.shared.checkMessage = "正在重启以完成更新..."
                }

                try Self.launchDetachedInstallerScript(
                    currentPID: currentPID,
                    stagedAppURL: stagedAppURL,
                    targetAppURL: targetAppURL,
                    tempRootURL: tempDir
                )

                try? await Task.sleep(nanoseconds: 250_000_000)

                await MainActor.run {
                    NSApp.terminate(nil)
                }
            } catch {
                try? FileManager.default.removeItem(at: tempDir)
                await MainActor.run {
                    let updater = UpdateChecker.shared
                    updater.activeTempDirectory = nil
                    updater.state = .failed(message: error.localizedDescription, fallbackURL: info.htmlURL)
                    updater.checkMessage = error.localizedDescription
                }
            }
        }
    }

    // MARK: - Target Resolution & Helpers

    private func resolvedInstallTargetURL() -> URL {
        let currentURL = Bundle.main.bundleURL.standardizedFileURL
        // If user launched directly from a read-only mounted DMG volume, install into /Applications instead.
        if currentURL.path.hasPrefix("/Volumes/") || !FileManager.default.isWritableFile(atPath: currentURL.deletingLastPathComponent().path) {
            return URL(fileURLWithPath: "/Applications/ChestDock.app")
        }
        return currentURL
    }

    private func finishCheckError(_ message: String, isUserInitiated: Bool) {
        isChecking = false
        checkMessage = message
        state = .failed(message: message, fallbackURL: releasesWebURL)
        if isUserInitiated {
            let alert = NSAlert()
            alert.messageText = "检查更新"
            alert.informativeText = message
            alert.alertStyle = .informational
            alert.addButton(withTitle: "好")
            alert.runModal()
        }
    }

    private func presentUpdateAlert(for info: ReleaseUpdateInfo) {
        let alert = NSAlert()
        alert.messageText = "发现 ChestDock 新版本 (v\(info.version))"
        alert.informativeText = info.releaseNotes.isEmpty ? "点击立即下载并自动更新到最新版本。" : info.releaseNotes
        alert.alertStyle = .informational

        if info.dmgAsset != nil {
            alert.addButton(withTitle: "立即下载并更新")
            alert.addButton(withTitle: "前往 GitHub")
            alert.addButton(withTitle: "稍后再说")

            let response = alert.runModal()
            if response == .alertFirstButtonReturn {
                SettingsWindowController.shared.showSettings(tab: .about)
                downloadAndInstall(info)
            } else if response == .alertSecondButtonReturn {
                NSWorkspace.shared.open(info.htmlURL)
            }
        } else {
            alert.addButton(withTitle: "前往下载")
            alert.addButton(withTitle: "稍后再说")
            if alert.runModal() == .alertFirstButtonReturn {
                NSWorkspace.shared.open(info.htmlURL)
            }
        }
    }

    // MARK: - Pure / Nonisolated Utilities (Testable)

    nonisolated static func parseReleaseDTO(
        _ dto: GitHubReleaseDTO,
        fallbackReleasesURL: URL
    ) -> ReleaseUpdateInfo {
        let version = dto.tagName.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
        let notes = (dto.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let htmlURL = URL(string: dto.htmlUrl) ?? fallbackReleasesURL

        let dmgAsset: ReleaseAssetInfo? = dto.assets
            .first(where: { $0.name.lowercased().hasSuffix(".dmg") })
            .flatMap { assetDTO in
                guard let url = URL(string: assetDTO.browserDownloadUrl) else { return nil }
                let sha256: String?
                if let rawDigest = assetDTO.digest, rawDigest.lowercased().hasPrefix("sha256:") {
                    sha256 = String(rawDigest.dropFirst("sha256:".count))
                } else {
                    sha256 = nil
                }
                return ReleaseAssetInfo(
                    name: assetDTO.name,
                    downloadURL: url,
                    size: assetDTO.size,
                    sha256Digest: sha256
                )
            }

        return ReleaseUpdateInfo(
            version: version,
            releaseNotes: notes,
            htmlURL: htmlURL,
            dmgAsset: dmgAsset
        )
    }

    nonisolated static func compareVersions(_ v1: String, _ v2: String) -> Int {
        let parts1 = v1.split(separator: ".").compactMap { Int($0) }
        let parts2 = v2.split(separator: ".").compactMap { Int($0) }
        let maxCount = max(parts1.count, parts2.count)
        for i in 0..<maxCount {
            let p1 = i < parts1.count ? parts1[i] : 0
            let p2 = i < parts2.count ? parts2[i] : 0
            if p1 > p2 { return 1 }
            if p1 < p2 { return -1 }
        }
        return 0
    }

    nonisolated static func sha256Hex(of fileURL: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }

        var hasher = SHA256()
        while autoreleasepool(invoking: {
            let chunk = handle.readData(ofLength: 1_048_576)
            if chunk.isEmpty { return false }
            hasher.update(data: chunk)
            return true
        }) {}

        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    nonisolated static func mountDMG(at dmgURL: URL) throws -> URL {
        let (exitCode, stdoutData, stderrText) = runCommandData(
            "/usr/bin/hdiutil",
            arguments: ["attach", "-nobrowse", "-readonly", "-plist", dmgURL.path]
        )
        guard exitCode == 0 else {
            throw SelfUpdateError.mountFailed(stderrText.isEmpty ? "exit \(exitCode)" : stderrText)
        }

        guard let plist = try PropertyListSerialization.propertyList(from: stdoutData, format: nil) as? [String: Any],
              let entities = plist["system-entities"] as? [[String: Any]] else {
            throw SelfUpdateError.mountFailed("无法解析挂载点信息")
        }

        for entity in entities {
            if let mountPath = entity["mount-point"] as? String, !mountPath.isEmpty {
                return URL(fileURLWithPath: mountPath, isDirectory: true)
            }
        }
        throw SelfUpdateError.mountFailed("未找到有效挂载路径")
    }

    nonisolated static func detachDMG(mountPoint: URL) {
        guard FileManager.default.fileExists(atPath: mountPoint.path) else { return }
        _ = runCommand("/usr/bin/hdiutil", arguments: ["detach", mountPoint.path, "-force"])
    }

    nonisolated static func findAppBundle(in directory: URL) -> URL? {
        let preferred = directory.appendingPathComponent("ChestDock.app", isDirectory: true)
        if FileManager.default.fileExists(atPath: preferred.path) {
            return preferred
        }
        let items = (try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )) ?? []
        return items.first(where: { $0.pathExtension.lowercased() == "app" })
    }

    nonisolated static func launchDetachedInstallerScript(
        currentPID: Int32,
        stagedAppURL: URL,
        targetAppURL: URL,
        tempRootURL: URL
    ) throws {
        let scriptURL = tempRootURL.appendingPathComponent("apply_update.sh")
        let script = """
        #!/bin/sh
        set -eu
        OLD_PID="$1"
        STAGED_APP="$2"
        TARGET_APP="$3"
        TEMP_ROOT="$4"
        BACKUP_APP="${TARGET_APP}.old.$$"

        # Wait up to 10 seconds for running ChestDock process to exit cleanly
        COUNT=0
        while kill -0 "$OLD_PID" 2>/dev/null; do
          COUNT=$((COUNT + 1))
          if [ "$COUNT" -ge 50 ]; then
            kill -9 "$OLD_PID" 2>/dev/null || true
            break
          fi
          sleep 0.2
        done

        # Stop embedded FinderSync extension so bundle files are not held open
        pkill -x ChestDockFinderSync 2>/dev/null || true
        sleep 0.2

        # Atomic backup and swap with rollback on failure
        HAD_BACKUP=0
        if [ -e "$TARGET_APP" ]; then
          rm -rf "$BACKUP_APP"
          mv "$TARGET_APP" "$BACKUP_APP"
          HAD_BACKUP=1
        fi

        if mv "$STAGED_APP" "$TARGET_APP"; then
          if [ "$HAD_BACKUP" -eq 1 ]; then
            rm -rf "$BACKUP_APP"
          fi
        else
          if [ "$HAD_BACKUP" -eq 1 ] && [ -e "$BACKUP_APP" ]; then
            mv "$BACKUP_APP" "$TARGET_APP" || true
          fi
          exit 1
        fi

        # Refresh LaunchServices and embedded FinderSync extension if present
        LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
        if [ -x "$LSREGISTER" ]; then
          "$LSREGISTER" -f -R -trusted "$TARGET_APP" >/dev/null 2>&1 || true
        fi

        APPEX="$TARGET_APP/Contents/PlugIns/ChestDockFinderSync.appex"
        if [ -d "$APPEX" ]; then
          /usr/bin/pluginkit -a "$APPEX" >/dev/null 2>&1 || true
          if /usr/bin/pluginkit -m -i com.chestdock.app.FinderSync 2>/dev/null | grep -q "^+"; then
            /usr/bin/pluginkit -e use -i com.chestdock.app.FinderSync >/dev/null 2>&1 || true
            /usr/bin/killall Finder >/dev/null 2>&1 || true
          fi
        fi

        /usr/bin/open "$TARGET_APP" >/dev/null 2>&1 || true
        rm -rf "$TEMP_ROOT" >/dev/null 2>&1 || true
        """

        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/sh")
        proc.arguments = [
            scriptURL.path,
            String(currentPID),
            stagedAppURL.path,
            targetAppURL.path,
            tempRootURL.path
        ]
        proc.standardInput = FileHandle.nullDevice
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        try proc.run()
    }

    nonisolated private static func runCommand(_ launchPath: String, arguments: [String]) -> Int32 {
        let (code, _, _) = runCommandData(launchPath, arguments: arguments)
        return code
    }

    nonisolated private static func runCommandData(_ launchPath: String, arguments: [String]) -> (Int32, Data, String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: launchPath)
        proc.arguments = arguments
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe
        do {
            try proc.run()
            proc.waitUntilExit()
        } catch {
            return (-1, Data(), error.localizedDescription)
        }
        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        let errStr = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return (proc.terminationStatus, outData, errStr)
    }
}

// MARK: - GitHub API DTOs

struct GitHubReleaseAssetDTO: Decodable {
    let name: String
    let browserDownloadUrl: String
    let size: Int64
    let digest: String?

    enum CodingKeys: String, CodingKey {
        case name
        case browserDownloadUrl = "browser_download_url"
        case size
        case digest
    }
}

struct GitHubReleaseDTO: Decodable {
    let tagName: String
    let body: String?
    let htmlUrl: String
    let assets: [GitHubReleaseAssetDTO]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case body
        case htmlUrl = "html_url"
        case assets
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.tagName = try container.decode(String.self, forKey: .tagName)
        self.body = try? container.decode(String.self, forKey: .body)
        self.htmlUrl = try container.decode(String.self, forKey: .htmlUrl)
        self.assets = (try? container.decode([GitHubReleaseAssetDTO].self, forKey: .assets)) ?? []
    }
}

// MARK: - URLSessionDownloadDelegate

private final class DownloadProgressDelegate: NSObject, URLSessionDownloadDelegate {
    private let destinationURL: URL
    private let expectedTotalBytes: Int64
    private let onProgress: @Sendable (Int64, Int64) -> Void
    private let onCompletion: @Sendable (Result<URL, Error>) -> Void
    private var didFinish = false

    init(
        destinationURL: URL,
        expectedTotalBytes: Int64,
        onProgress: @escaping @Sendable (Int64, Int64) -> Void,
        onCompletion: @escaping @Sendable (Result<URL, Error>) -> Void
    ) {
        self.destinationURL = destinationURL
        self.expectedTotalBytes = expectedTotalBytes
        self.onProgress = onProgress
        self.onCompletion = onCompletion
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let total = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : expectedTotalBytes
        onProgress(totalBytesWritten, total)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        guard !didFinish else { return }

        if let http = downloadTask.response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            didFinish = true
            onCompletion(.failure(SelfUpdateError.httpError(http.statusCode)))
            return
        }

        do {
            let fm = FileManager.default
            if fm.fileExists(atPath: destinationURL.path) {
                try fm.removeItem(at: destinationURL)
            }
            try fm.moveItem(at: location, to: destinationURL)
            didFinish = true
            onCompletion(.success(destinationURL))
        } catch {
            didFinish = true
            onCompletion(.failure(error))
        }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        guard let error, !didFinish else { return }
        didFinish = true
        onCompletion(.failure(error))
    }
}
