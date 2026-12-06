<div align="center">

<img src="ChestDock/Resources/Assets.xcassets/AppIcon.appiconset/icon_512x512@2x.png" width="112" alt="ChestDock Icon" />

<h1>ChestDock</h1>

<p>给 macOS Dock 加一个类似 iOS 的应用收纳抽屉，顺带补齐访达右键新建文件和快捷打开目录。</p>

<p>
  <a href="https://github.com/Minato-chen/ChestDock/releases/latest"><img src="https://img.shields.io/github/v/release/Minato-chen/ChestDock?style=flat-square&color=007AFF" alt="Latest Release" /></a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B-lightgrey?style=flat-square" alt="macOS 14.0+" />
  <img src="https://img.shields.io/badge/Swift-5.9-F05138?style=flat-square" alt="Swift 5.9" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-green?style=flat-square" alt="MIT License" /></a>
</p>

<p>
  <a href="#安装与启用">下载安装</a> ·
  <a href="#主要功能">主要功能</a> ·
  <a href="#快捷键与手势">快捷键</a> ·
  <a href="#隐私与权限">隐私与权限</a> ·
  <a href="README.md">English</a>
</p>

<br />

<img src="docs/preview.jpg" width="600" alt="ChestDock Preview" />

</div>

---

## 主要功能

用纯原生 Swift（`SwiftUI` + `AppKit`）写的一个 macOS 小工具。最初是为了把 Dock 上一堆常用软件按分类收起来，后来又顺手把访达右键新建文件和终端/编辑器打开目录也集成进来了。

### Dock 应用收纳抽屉
- **分类与分页气泡**：点击 Dock 图标（或可选的菜单栏图标）弹出毛玻璃网格，顶部切换分类，支持触控板左右滑动和鼠标滚轮翻页，自动适配 Dock 在底部、左侧或右侧。点开应用后自动收起，按住 `⌘` 或 `⌥` 点击可以连续打开多个应用。
- **钉住与悬浮球**：可以钉在桌面上并拖到任意位置。如果在设置里开启悬浮收纳，钉住后还能缩成一个 `38×38` 的小方块贴在屏幕边缘，单击原位展开。
- **网格与 Dock 图标**：支持设置 `1~5` 行 × `1~9` 列和 `36~96 pt` 图标大小；Dock 图标可以显示当前应用的 `2×2` / `3×3` 缩略图，也可以保持静态图标。直接把 `.app` 拖到气泡或 Dock 图标上就能添加。

### 访达右键菜单（可选开启）
- **新建文件**：在桌面或任意文件夹右键直接新建常用文档，内置 `Markdown`、`TXT`、`PowerPoint`、`Word`、`Excel`、`Pages`、`Numbers`、`Keynote`。Office 和 iWork 格式内置了真实的空白模板，不会出现 0 字节文件打不开的问题。新建后在当前目录自动防重名静默生成（`未命名.md`、`未命名 2.md`…），不额外弹出访达窗口。往 `~/Library/Application Support/ChestDock/Templates/` 丢入任意文件就能添加自定义模板。
- **其他应用打开**：右键空白处、文件夹或文件，直接用常用终端或编辑器打开（自动探测本机已安装的 `iTerm`、`VSCode`、`终端`、`Cursor`、`Warp`、`Ghostty`、`Zed`、`Xcode`、`Sublime Text` 等，也可以在设置里手动添加任意 `.app`）。终端类选中文件时会自动打开它的父目录，编辑器类直接打开选中的文件或目录。
- **菜单样式**：默认把「新建文件」和「其他应用打开」直接平铺在右键一级菜单，也可以在设置里切回收纳到 `ChestDock` 子菜单下，并可按需开关菜单图标。

### 软件内更新
- 在 **设置 → 关于** 可以检查 GitHub 最新版本并直接在应用内下载 `.dmg`（显示实时进度，支持取消），校验 SHA-256 摘要后自动替换并重启，同时保留手动前往 GitHub 下载的入口。

---

## 安装与启用

1. 前往 [**GitHub Releases**](https://github.com/Minato-chen/ChestDock/releases/latest) 下载最新的 `ChestDock-*.dmg`（Apple Silicon / Intel 通用包，要求 macOS 14.0+）。
2. 打开 `.dmg`，把 **ChestDock.app** 拖进 **应用程序（Applications）** 文件夹。
3. 如需使用访达右键菜单，打开 **ChestDock 设置 → 访达右键**，点击 **启用并刷新访达**（或在 **系统设置 → 登录项与扩展** 中手动勾选 `ChestDock 访达扩展`）。

<details>
<summary>首次打开提示“无法验证开发者”怎么处理</summary>

由于是个人本地签名构建，没有 Apple 公证，首次打开被系统拦截时：

1. 在 **应用程序** 里右键（或 `⌃` + 左键）`ChestDock.app` → **打开**，在弹窗里再点一次 **打开**；或
2. 打开 **系统设置 → 隐私与安全性**，点底部的 **仍要打开**。

</details>

---

## 快捷键与手势

<details>
<summary>查看全部快捷键与鼠标手势</summary>

| 操作 | 说明 | 备注 |
| :--- | :--- | :--- |
| `Esc` | 关闭气泡面板 | 钉住状态下同样有效 |
| `←` / `→` | 上一页 / 下一页 | 也支持触控板左右滑或滚轮横向滚动 |
| `⌘ + ←` / `⌘ + →`（或 `⌥`） | 上一个 / 下一个分类 | — |
| `Tab` / `⇧ + Tab` | 循环切换分类 | — |
| `⌘ + 点击` 或 `⌥ + 点击` | 启动应用但不关闭面板 | 适合一次开多个软件 |
| `⌘,` | 打开设置 | 也可通过右键菜单进入 |
| 钉住快捷键（如 `⌘P`） | 钉住 / 取消钉住 | 默认关闭，可在设置中开启并修改 |
| 收起快捷键（如 `⌘M`） | 折叠为悬浮球 / 展开 | 默认关闭，可在设置中开启并修改 |
| 双击顶部横条 | 折叠为悬浮球 | 需在设置中开启悬浮收纳 |

</details>

---

## 隐私与权限

- **无统计与追踪**：不收集使用数据、崩溃日志或任何个人信息。
- **本地存储**：分类、偏好设置、访达右键配置与自定义模板全部存在本地 `~/Library/Application Support/ChestDock/`（`state.json`、`finder_menu_config.json`、`Templates/`）。
- **网络请求**：仅在检查更新时请求 `https://api.github.com/repos/Minato-chen/ChestDock/releases/latest`，以及在你主动点击更新时从 GitHub Releases 下载 `.dmg`。自动检查可在设置里关闭。
- **辅助功能权限（可选）**：仅用来读取 Dock 上 ChestDock 图标的精确位置，让气泡小尾巴对齐更准；不授权时会按鼠标位置估算，不影响正常使用。
- **访达扩展（可选）**：运行在系统沙盒内（`com.apple.FinderSync`），只负责展示右键菜单并把点击动作交给主程序，不需要时可随时关闭。

---

## 从源码构建

需要 macOS 14.0+ 和 Xcode 16.0+（Swift 5.9）：

```bash
git clone https://github.com/Minato-chen/ChestDock.git
cd ChestDock
open ChestDock.xcodeproj
```

修改过 `project.yml` 后，可以用 [XcodeGen](https://github.com/yonaskolb/XcodeGen) 重新生成工程：

```bash
xcodegen generate
```

---

## 开源许可

[MIT](LICENSE)
