import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct FinderSettingsTab: View {
    @ObservedObject private var syncService = FinderConfigSyncService.shared
    @ObservedObject private var extensionManager = FinderExtensionManager.shared
    @State private var showUninstalledApps = false

    var body: some View {
        Form {
            extensionStatusSection
            menuDisplaySection
            newFileTemplatesSection
            openWithAppsSection
        }
        .formStyle(.grouped)
        .onAppear {
            extensionManager.checkStatus()
            syncService.refreshCustomTemplates()
        }
    }

    // MARK: - Section 1: Extension Status

    private var extensionStatusSection: some View {
        Section("访达右键扩展") {
            HStack(spacing: 10) {
                Image(systemName: extensionManager.isRegistered ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(extensionManager.isRegistered ? .green : .orange)
                    .font(.system(size: 16))

                VStack(alignment: .leading, spacing: 2) {
                    Text(extensionManager.isRegistered ? "访达扩展已启用" : "访达扩展未启用")
                        .font(.system(size: 13, weight: .medium))
                    Text(extensionManager.statusMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    extensionManager.repairAndRegister()
                } label: {
                    if extensionManager.isChecking {
                        ProgressView().controlSize(.small)
                    } else {
                        Text(extensionManager.isRegistered ? "刷新访达" : "启用并刷新访达")
                    }
                }
                .disabled(extensionManager.isChecking)

                Button("系统设置") {
                    extensionManager.openSystemSettingsExtensions()
                }
            }

            Toggle("启用访达右键快捷菜单", isOn: $syncService.config.isEnabled)
        }
    }

    // MARK: - Section 2: Menu Display

    private var menuDisplaySection: some View {
        Section("菜单样式") {
            Picker("菜单显示层级", selection: $syncService.config.layout) {
                ForEach(FinderMenuLayout.allCases) { layout in
                    Text(layout.title).tag(layout)
                }
            }
            .pickerStyle(.segmented)

            Toggle("在右键菜单中显示文档与应用图标", isOn: $syncService.config.showMenuIcons)
            Toggle("显示「新建文件」子菜单", isOn: $syncService.config.showNewFileMenu)
            Toggle("显示「其他应用打开」子菜单", isOn: $syncService.config.showOpenWithMenu)

            Text("新建文件后会自动生成不重名文件（如 未命名.md）并在访达中高亮选中，按回车即可直接重命名，无需任何辅助功能权限。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Section 3: New File Templates

    private var newFileTemplatesSection: some View {
        Section {
            ForEach($syncService.config.templates) { $template in
                HStack(spacing: 10) {
                    Toggle("", isOn: $template.isEnabled)
                        .labelsHidden()

                    if let icon = fileIcon(forExtension: template.fileExtension) {
                        Image(nsImage: icon)
                            .resizable()
                            .frame(width: 18, height: 18)
                    }

                    Text(template.displayName)
                        .font(.system(size: 13, weight: .medium))

                    if !template.fileExtension.isEmpty {
                        Text(".\(template.fileExtension)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }

                    if !template.isBuiltIn {
                        Text("自定义")
                            .font(.caption2)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.accentColor.opacity(0.15)))
                            .foregroundStyle(Color.accentColor)
                    }

                    Spacer()

                    reorderButtons(
                        index: syncService.config.templates.firstIndex(where: { $0.id == template.id }),
                        count: syncService.config.templates.count,
                        moveUp: { idx in
                            syncService.moveTemplates(fromOffsets: IndexSet(integer: idx), toOffset: idx - 1)
                        },
                        moveDown: { idx in
                            syncService.moveTemplates(fromOffsets: IndexSet(integer: idx), toOffset: idx + 2)
                        }
                    )
                }
            }

            HStack {
                Button {
                    syncService.openCustomTemplatesFolder()
                } label: {
                    Label("打开自定义模板目录", systemImage: "folder")
                }

                Button {
                    syncService.refreshCustomTemplates()
                } label: {
                    Label("刷新模板", systemImage: "arrow.clockwise")
                }

                Spacer()

                Text("将任意文件放入模板目录即可出现在「新建文件」中")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("新建文件模板")
        }
    }

    // MARK: - Section 4: Open With Apps

    private var openWithAppsSection: some View {
        Section {
            let visibleIndices = syncService.config.openWithApps.indices.filter { idx in
                let app = syncService.config.openWithApps[idx]
                return showUninstalledApps || !app.isBuiltIn || syncService.isAppInstalled(app)
            }

            if visibleIndices.isEmpty {
                Text("未检测到已安装的预设终端或编辑器，可点击下方「添加应用...」手动选择。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(visibleIndices, id: \.self) { idx in
                    let app = syncService.config.openWithApps[idx]
                    let installedURL = syncService.resolveInstalledAppURL(for: app)

                    HStack(spacing: 10) {
                        Toggle(
                            "",
                            isOn: Binding(
                                get: { syncService.config.openWithApps[idx].isEnabled },
                                set: { syncService.config.openWithApps[idx].isEnabled = $0 }
                            )
                        )
                        .labelsHidden()
                        .disabled(installedURL == nil)

                        if let url = installedURL {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                                .resizable()
                                .frame(width: 20, height: 20)
                        } else {
                            Image(systemName: "app.dashed")
                                .frame(width: 20, height: 20)
                                .foregroundStyle(.tertiary)
                        }

                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 6) {
                                Text(app.displayName)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(installedURL == nil ? .secondary : .primary)

                                Text(categoryLabel(app.category))
                                    .font(.caption2)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(Capsule().fill(Color.primary.opacity(0.08)))
                                    .foregroundStyle(.secondary)

                                if installedURL == nil {
                                    Text("未安装")
                                        .font(.caption2)
                                        .foregroundStyle(.orange)
                                }
                            }
                        }

                        Spacer()

                        reorderButtons(
                            index: idx,
                            count: syncService.config.openWithApps.count,
                            moveUp: { i in
                                syncService.moveOpenWithApps(fromOffsets: IndexSet(integer: i), toOffset: i - 1)
                            },
                            moveDown: { i in
                                syncService.moveOpenWithApps(fromOffsets: IndexSet(integer: i), toOffset: i + 2)
                            }
                        )

                        if !app.isBuiltIn {
                            Button(role: .destructive) {
                                syncService.removeCustomApp(id: app.id)
                            } label: {
                                Image(systemName: "trash")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.borderless)
                            .help("移除此应用")
                        }
                    }
                }
            }

            HStack {
                Button {
                    presentAddApplicationPanel()
                } label: {
                    Label("添加应用...", systemImage: "plus.circle")
                }

                Toggle("显示未安装的预设应用", isOn: $showUninstalledApps)
                    .toggleStyle(.checkbox)
                    .font(.caption)

                Spacer()

                Button("恢复默认") {
                    syncService.resetToDefaults()
                }
                .font(.caption)
            }
        } header: {
            Text("其他应用打开（终端自动定位至目录，编辑器直接打开文件/文件夹）")
        }
    }

    // MARK: - Helpers

    @ViewBuilder
    private func reorderButtons(
        index: Int?,
        count: Int,
        moveUp: @escaping (Int) -> Void,
        moveDown: @escaping (Int) -> Void
    ) -> some View {
        if let idx = index {
            HStack(spacing: 2) {
                Button {
                    moveUp(idx)
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 10, weight: .semibold))
                }
                .buttonStyle(.borderless)
                .disabled(idx <= 0)

                Button {
                    moveDown(idx)
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                }
                .buttonStyle(.borderless)
                .disabled(idx >= count - 1)
            }
        }
    }

    private func categoryLabel(_ category: OpenWithAppCategory) -> String {
        switch category {
        case .terminal: return "终端"
        case .editor: return "编辑器"
        case .other: return "应用"
        }
    }

    private func fileIcon(forExtension ext: String) -> NSImage? {
        let type = UTType(filenameExtension: ext) ?? .data
        return NSWorkspace.shared.icon(for: type)
    }

    private func presentAddApplicationPanel() {
        let panel = NSOpenPanel()
        panel.title = "选择要添加到「其他应用打开」的应用程序"
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.applicationBundle]

        if panel.runModal() == .OK {
            for url in panel.urls {
                syncService.addCustomApp(at: url)
            }
        }
    }
}
