<div align="center">

<img src="ChestDock/Resources/Assets.xcassets/AppIcon.appiconset/icon_512x512@2x.png" width="112" alt="ChestDock Icon" />

<h1>ChestDock</h1>

<p>iOS-style app folders for the macOS Dock, plus quick Finder right-click actions.</p>

<p>
  <a href="https://github.com/Minato-chen/ChestDock/releases/latest"><img src="https://img.shields.io/github/v/release/Minato-chen/ChestDock?style=flat-square&color=007AFF" alt="Latest Release" /></a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B-lightgrey?style=flat-square" alt="macOS 14.0+" />
  <img src="https://img.shields.io/badge/Swift-5.9-F05138?style=flat-square" alt="Swift 5.9" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-green?style=flat-square" alt="MIT License" /></a>
</p>

<p>
  <a href="#installation">Install</a> ·
  <a href="#what-it-does">Features</a> ·
  <a href="#shortcuts--gestures">Shortcuts</a> ·
  <a href="#privacy--permissions">Privacy</a> ·
  <a href="README_zh.md">简体中文</a>
</p>

<br />

<img src="docs/preview.jpg" width="600" alt="ChestDock Preview" />

</div>

---

## What It Does

ChestDock is a small native macOS utility written in Swift (`SwiftUI` + `AppKit`). It started as a way to keep the Dock clean without losing quick access to apps, and later added a lightweight Finder extension for creating files and opening folders in terminals or editors.

### Dock App Drawer
- **Paginated popover**: Click the Dock icon (or optional Menu Bar icon) to open a categorized app grid. Supports Bottom, Left, and Right Dock positions, trackpad horizontal swipes, and scroll-wheel paging. Hold `⌘` or `⌥` while clicking an app to keep the popover open.
- **Pin and collapse**: Pin the popover to keep it on screen and drag it anywhere. When floating mode is enabled, you can shrink a pinned panel into a `38×38` pill that snaps to screen edges.
- **Custom grid & Dock icon**: Adjust rows (`1–5`), columns (`1–9`), and icon size (`36–96 pt`). The Dock icon can show a `2×2` or `3×3` preview of your apps, or stay as the static icon. Drag `.app` bundles onto the bubble or Dock icon to add them.

### Finder Right-Click Menu (Optional)
- **New File**: Create blank files directly from Finder's context menu (`Markdown`, `TXT`, `PowerPoint`, `Word`, `Excel`, `Pages`, `Numbers`, `Keynote`). Office and iWork formats copy real minimal blank templates rather than empty 0-byte files. Files are created silently in the current directory with automatic numbering (`Untitled.md`, `Untitled 2.md`, ...), without popping up extra Finder windows. Drop your own files into `~/Library/Application Support/ChestDock/Templates/` to add custom templates.
- **Open With**: Open the current folder, selected folder, or selected files in your terminal or editor (`iTerm`, `VSCode`, `Terminal`, `Cursor`, `Warp`, `Ghostty`, `Zed`, `Xcode`, `Sublime Text`, etc.). Installed tools are detected automatically, and you can add any `.app` in Settings. Terminals always resolve file selections to their parent directory.
- **Menu layout**: Show **New File** and **Open With** directly at the top level of Finder's context menu, or group them under a single `ChestDock` submenu.

### In-App Updates
- Check for updates under **Settings → About**, download the `.dmg` with progress tracking, verify its SHA-256 digest (when provided by GitHub Releases), and replace + relaunch automatically. You can also download manually from GitHub Releases at any time.

---

## Installation

1. Download `ChestDock-*.dmg` from [**GitHub Releases**](https://github.com/Minato-chen/ChestDock/releases/latest) (Universal binary for Apple Silicon and Intel, macOS 14.0+).
2. Open the `.dmg` and drag **ChestDock.app** into **Applications**.
3. To enable the Finder right-click menu, open **ChestDock → Settings → Finder Right-Click** and click **Enable & Refresh Finder** (or enable `ChestDock 访达扩展` in **System Settings → Login Items & Extensions**).

<details>
<summary>First launch note (ad-hoc signed build)</summary>

ChestDock is signed ad-hoc without an Apple Developer notarization certificate. If Gatekeeper blocks it on first launch:

1. In **Applications**, right-click (or `⌃` + Click) `ChestDock.app` → **Open**, then click **Open**; or
2. Go to **System Settings → Privacy & Security** and click **Open Anyway**.

</details>

---

## Shortcuts & Gestures

<details>
<summary>Keyboard shortcuts and mouse gestures</summary>

| Input | Action | Notes |
| :--- | :--- | :--- |
| `Esc` | Close popover | Works even when pinned |
| `←` / `→` | Previous / Next page | Also works with horizontal trackpad swipe or scroll wheel |
| `⌘ + ←` / `⌘ + →` (or `⌥`) | Previous / Next category | — |
| `Tab` / `⇧ + Tab` | Cycle categories forward / backward | — |
| `⌘ + Click` or `⌥ + Click` | Launch app without closing popover | Useful for launching multiple apps |
| `⌘,` | Open Settings | Also available from right-click menu |
| Pin shortcut (e.g. `⌘P`) | Pin / Unpin popover | Off by default; enable in Settings |
| Collapse shortcut (e.g. `⌘M`) | Collapse / Expand pinned popover | Off by default; enable in Settings |
| Double-click top handle | Collapse pinned popover | Requires floating handle enabled in Settings |

</details>

---

## Privacy & Permissions

- **No telemetry**: No analytics, crash reporting, or tracking.
- **Local storage**: App categories, preferences, Finder menu config, and custom templates live in `~/Library/Application Support/ChestDock/` (`state.json`, `finder_menu_config.json`, `Templates/`).
- **Network requests**: Only used by the updater to query `https://api.github.com/repos/Minato-chen/ChestDock/releases/latest` and download `.dmg` releases from GitHub when you choose to update. Auto-check can be turned off in Settings.
- **Accessibility (optional)**: Only used to read ChestDock's Dock icon position (`com.apple.dock`) for exact tail alignment. Without it, ChestDock falls back to cursor-position geometry and still works normally.
- **Finder Sync Extension (optional)**: Runs sandboxed (`com.apple.FinderSync`), only renders the right-click menu, and forwards clicks to `ChestDock.app`. Can be disabled at any time.

---

## Build from Source

Requires macOS 14.0+ and Xcode 16.0+ (Swift 5.9).

```bash
git clone https://github.com/Minato-chen/ChestDock.git
cd ChestDock
open ChestDock.xcodeproj
```

If you edit `project.yml`, regenerate the Xcode project with [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```bash
xcodegen generate
```

---

## License

[MIT](LICENSE)
