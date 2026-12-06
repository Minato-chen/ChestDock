import Foundation

enum FinderMenuLayout: String, Codable, CaseIterable, Identifiable {
    case flat
    case grouped

    var id: String { rawValue }

    var title: String {
        switch self {
        case .flat: return "平铺为一级菜单"
        case .grouped: return "收纳至 ChestDock 子菜单"
        }
    }
}

struct FileTemplateItem: Codable, Identifiable, Equatable, Hashable {
    var id: String
    var displayName: String
    var fileExtension: String
    /// Resource filename inside `Resources/FileTemplates/` (nil means empty UTF-8 text file or custom template).
    var bundledTemplateName: String?
    /// Absolute path for user-supplied templates in `~/Library/Application Support/ChestDock/Templates/`.
    var customTemplatePath: String?
    var isEnabled: Bool
    var isBuiltIn: Bool

    static let builtInDefaults: [FileTemplateItem] = [
        FileTemplateItem(
            id: "md",
            displayName: "Markdown",
            fileExtension: "md",
            bundledTemplateName: "blank.md",
            customTemplatePath: nil,
            isEnabled: true,
            isBuiltIn: true
        ),
        FileTemplateItem(
            id: "txt",
            displayName: "TXT",
            fileExtension: "txt",
            bundledTemplateName: "blank.txt",
            customTemplatePath: nil,
            isEnabled: true,
            isBuiltIn: true
        ),
        FileTemplateItem(
            id: "pptx",
            displayName: "PowerPoint",
            fileExtension: "pptx",
            bundledTemplateName: "blank.pptx",
            customTemplatePath: nil,
            isEnabled: true,
            isBuiltIn: true
        ),
        FileTemplateItem(
            id: "docx",
            displayName: "Word",
            fileExtension: "docx",
            bundledTemplateName: "blank.docx",
            customTemplatePath: nil,
            isEnabled: true,
            isBuiltIn: true
        ),
        FileTemplateItem(
            id: "xlsx",
            displayName: "Excel",
            fileExtension: "xlsx",
            bundledTemplateName: "blank.xlsx",
            customTemplatePath: nil,
            isEnabled: true,
            isBuiltIn: true
        ),
        FileTemplateItem(
            id: "pages",
            displayName: "Pages",
            fileExtension: "pages",
            bundledTemplateName: "blank.pages",
            customTemplatePath: nil,
            isEnabled: true,
            isBuiltIn: true
        ),
        FileTemplateItem(
            id: "numbers",
            displayName: "Numbers",
            fileExtension: "numbers",
            bundledTemplateName: "blank.numbers",
            customTemplatePath: nil,
            isEnabled: true,
            isBuiltIn: true
        ),
        FileTemplateItem(
            id: "key",
            displayName: "Keynote",
            fileExtension: "key",
            bundledTemplateName: "blank.key",
            customTemplatePath: nil,
            isEnabled: true,
            isBuiltIn: true
        )
    ]
}

enum OpenWithAppCategory: String, Codable, Equatable, Hashable {
    case terminal
    case editor
    case other
}

struct OpenWithAppItem: Codable, Identifiable, Equatable, Hashable {
    var id: String
    var displayName: String
    var bundleIdentifier: String?
    var customAppPath: String?
    var category: OpenWithAppCategory
    var isEnabled: Bool
    var isBuiltIn: Bool

    static let builtInCatalog: [OpenWithAppItem] = [
        OpenWithAppItem(
            id: "com.googlecode.iterm2",
            displayName: "iTerm",
            bundleIdentifier: "com.googlecode.iterm2",
            customAppPath: nil,
            category: .terminal,
            isEnabled: true,
            isBuiltIn: true
        ),
        OpenWithAppItem(
            id: "com.microsoft.VSCode",
            displayName: "VSCode",
            bundleIdentifier: "com.microsoft.VSCode",
            customAppPath: nil,
            category: .editor,
            isEnabled: true,
            isBuiltIn: true
        ),
        OpenWithAppItem(
            id: "com.apple.Terminal",
            displayName: "终端",
            bundleIdentifier: "com.apple.Terminal",
            customAppPath: nil,
            category: .terminal,
            isEnabled: true,
            isBuiltIn: true
        ),
        OpenWithAppItem(
            id: "com.todesktop.230313mzl4w4u92",
            displayName: "Cursor",
            bundleIdentifier: "com.todesktop.230313mzl4w4u92",
            customAppPath: nil,
            category: .editor,
            isEnabled: true,
            isBuiltIn: true
        ),
        OpenWithAppItem(
            id: "dev.warp.Warp-Stable",
            displayName: "Warp",
            bundleIdentifier: "dev.warp.Warp-Stable",
            customAppPath: nil,
            category: .terminal,
            isEnabled: true,
            isBuiltIn: true
        ),
        OpenWithAppItem(
            id: "com.mitchellh.ghostty",
            displayName: "Ghostty",
            bundleIdentifier: "com.mitchellh.ghostty",
            customAppPath: nil,
            category: .terminal,
            isEnabled: true,
            isBuiltIn: true
        ),
        OpenWithAppItem(
            id: "dev.zed.Zed",
            displayName: "Zed",
            bundleIdentifier: "dev.zed.Zed",
            customAppPath: nil,
            category: .editor,
            isEnabled: true,
            isBuiltIn: true
        ),
        OpenWithAppItem(
            id: "com.apple.dt.Xcode",
            displayName: "Xcode",
            bundleIdentifier: "com.apple.dt.Xcode",
            customAppPath: nil,
            category: .editor,
            isEnabled: false,
            isBuiltIn: true
        ),
        OpenWithAppItem(
            id: "com.sublimetext.4",
            displayName: "Sublime Text",
            bundleIdentifier: "com.sublimetext.4",
            customAppPath: nil,
            category: .editor,
            isEnabled: true,
            isBuiltIn: true
        ),
        OpenWithAppItem(
            id: "com.github.wez.wezterm",
            displayName: "WezTerm",
            bundleIdentifier: "com.github.wez.wezterm",
            customAppPath: nil,
            category: .terminal,
            isEnabled: true,
            isBuiltIn: true
        ),
        OpenWithAppItem(
            id: "net.kovidgoyal.kitty",
            displayName: "Kitty",
            bundleIdentifier: "net.kovidgoyal.kitty",
            customAppPath: nil,
            category: .terminal,
            isEnabled: true,
            isBuiltIn: true
        ),
        OpenWithAppItem(
            id: "org.alacritty",
            displayName: "Alacritty",
            bundleIdentifier: "org.alacritty",
            customAppPath: nil,
            category: .terminal,
            isEnabled: true,
            isBuiltIn: true
        )
    ]
}

struct FinderMenuConfig: Codable, Equatable {
    var version: Int = 1
    var isEnabled: Bool = true
    var layout: FinderMenuLayout = .flat
    var showMenuIcons: Bool = false
    var showNewFileMenu: Bool = true
    var showOpenWithMenu: Bool = true
    var templates: [FileTemplateItem] = FileTemplateItem.builtInDefaults
    var openWithApps: [OpenWithAppItem] = OpenWithAppItem.builtInCatalog

    static let defaultConfig = FinderMenuConfig()

    enum CodingKeys: String, CodingKey {
        case version, isEnabled, layout, showMenuIcons
        case showNewFileMenu, showOpenWithMenu, templates, openWithApps
    }

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.version = (try? container.decode(Int.self, forKey: .version)) ?? 1
        self.isEnabled = (try? container.decode(Bool.self, forKey: .isEnabled)) ?? true
        self.layout = (try? container.decode(FinderMenuLayout.self, forKey: .layout)) ?? .flat
        self.showMenuIcons = (try? container.decode(Bool.self, forKey: .showMenuIcons)) ?? false
        self.showNewFileMenu = (try? container.decode(Bool.self, forKey: .showNewFileMenu)) ?? true
        self.showOpenWithMenu = (try? container.decode(Bool.self, forKey: .showOpenWithMenu)) ?? true
        self.templates = (try? container.decode([FileTemplateItem].self, forKey: .templates)) ?? FileTemplateItem.builtInDefaults
        self.openWithApps = (try? container.decode([OpenWithAppItem].self, forKey: .openWithApps)) ?? OpenWithAppItem.builtInCatalog
    }

    func encodeToJSON() -> String? {
        guard let data = try? JSONEncoder().encode(self) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func decode(fromJSON json: String) -> FinderMenuConfig? {
        guard let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(FinderMenuConfig.self, from: data)
    }
}
