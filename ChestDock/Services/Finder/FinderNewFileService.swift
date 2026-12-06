import AppKit
import Foundation

enum FinderNewFileError: LocalizedError {
    case unknownTemplate(String)
    case invalidDirectory(String)
    case missingTemplateResource(String)

    var errorDescription: String? {
        switch self {
        case let .unknownTemplate(id):
            return "未找到文件模板：\(id)"
        case let .invalidDirectory(path):
            return "目标目录不存在或不可用：\(path)"
        case let .missingTemplateResource(name):
            return "缺少内置模板资源：\(name)"
        }
    }
}

struct FinderNewFileService {
    private let fileManager: FileManager
    private let bundle: Bundle

    init(fileManager: FileManager = .default, bundle: Bundle = .main) {
        self.fileManager = fileManager
        self.bundle = bundle
    }

    @discardableResult
    func createFile(
        template: FileTemplateItem,
        in directoryURL: URL,
        revealInFinder: Bool = false
    ) throws -> URL {
        let resolvedDir = try resolveDestinationDirectory(directoryURL)
        let baseName = defaultBaseName(for: template)
        let destinationURL = collisionFreeURL(
            in: resolvedDir,
            baseName: baseName,
            fileExtension: template.fileExtension
        )

        if let customPath = template.customTemplatePath, !customPath.isEmpty {
            let sourceURL = URL(fileURLWithPath: customPath)
            guard fileManager.fileExists(atPath: sourceURL.path) else {
                throw FinderNewFileError.missingTemplateResource(customPath)
            }
            try fileManager.copyItem(at: sourceURL, to: destinationURL)
        } else if let bundledName = template.bundledTemplateName, !bundledName.isEmpty {
            if let sourceURL = bundledTemplateURL(named: bundledName) {
                try fileManager.copyItem(at: sourceURL, to: destinationURL)
            } else if isPlainTextExtension(template.fileExtension) {
                try Data().write(to: destinationURL, options: .atomic)
            } else {
                throw FinderNewFileError.missingTemplateResource(bundledName)
            }
        } else {
            try Data().write(to: destinationURL, options: .atomic)
        }

        ensureWritableIfRegularFile(at: destinationURL)

        if revealInFinder {
            DispatchQueue.main.async {
                NSWorkspace.shared.activateFileViewerSelecting([destinationURL])
            }
        }

        return destinationURL
    }

    func resolveDestinationDirectory(_ url: URL) throws -> URL {
        let standardized = url.standardizedFileURL
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: standardized.path, isDirectory: &isDirectory) else {
            throw FinderNewFileError.invalidDirectory(standardized.path)
        }
        return isDirectory.boolValue ? standardized : standardized.deletingLastPathComponent()
    }

    func collisionFreeURL(in directory: URL, baseName: String, fileExtension: String) -> URL {
        let cleanExt = fileExtension.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        let existingLowercased = Set(
            ((try? fileManager.contentsOfDirectory(atPath: directory.path)) ?? [])
                .map { $0.lowercased() }
        )

        func makeName(index: Int?) -> String {
            let stem = index.map { "\(baseName) \($0)" } ?? baseName
            return cleanExt.isEmpty ? stem : "\(stem).\(cleanExt)"
        }

        let firstName = makeName(index: nil)
        if !existingLowercased.contains(firstName.lowercased()) {
            let candidate = directory.appendingPathComponent(firstName)
            if !fileManager.fileExists(atPath: candidate.path) {
                return candidate
            }
        }

        for idx in 2...10_000 {
            let candidateName = makeName(index: idx)
            if !existingLowercased.contains(candidateName.lowercased()) {
                let candidate = directory.appendingPathComponent(candidateName)
                if !fileManager.fileExists(atPath: candidate.path) {
                    return candidate
                }
            }
        }

        let fallbackName = cleanExt.isEmpty
            ? "\(baseName)-\(UUID().uuidString.prefix(8))"
            : "\(baseName)-\(UUID().uuidString.prefix(8)).\(cleanExt)"
        return directory.appendingPathComponent(fallbackName)
    }

    private func defaultBaseName(for template: FileTemplateItem) -> String {
        if !template.isBuiltIn {
            let trimmed = template.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return trimmed
            }
        }
        let preferred = Locale.preferredLanguages.first?.lowercased() ?? ""
        return preferred.hasPrefix("zh") ? "未命名" : "Untitled"
    }

    private func bundledTemplateURL(named resourceName: String) -> URL? {
        let nsName = resourceName as NSString
        let stem = nsName.deletingPathExtension
        let ext = nsName.pathExtension

        if let inSubdir = bundle.url(forResource: stem, withExtension: ext, subdirectory: "FileTemplates") {
            return inSubdir
        }
        if let atRoot = bundle.url(forResource: stem, withExtension: ext) {
            return atRoot
        }
        return nil
    }

    private func isPlainTextExtension(_ ext: String) -> Bool {
        let plain: Set<String> = ["md", "txt", "json", "yaml", "yml", "sh", "py", "swift", "html", "css", "js", "ts", "csv"]
        return plain.contains(ext.lowercased())
    }

    private func ensureWritableIfRegularFile(at url: URL) {
        var isDir: ObjCBool = false
        guard fileManager.fileExists(atPath: url.path, isDirectory: &isDir), !isDir.boolValue else { return }
        if !fileManager.isWritableFile(atPath: url.path) {
            try? fileManager.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path)
        }
    }
}
