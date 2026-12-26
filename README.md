<p align="center">
  <img src="assets/icon.png" width="128" height="128" alt="BerryDock Icon" />
</p>

<h1 align="center">BerryDock</h1>

<p align="center">
  <strong>Native macOS Companion Workbench for BlackBerry 10 OS Devices</strong><br/>
  <em>Supports Passport · Classic · Q10 · Q5 · Z30 · Z10 · Leap · Z3 · Porsche Design P'9982/P'9983</em>
</p>

<p align="center">
  <a href="README.zh-CN.md">简体中文文档</a> ·
  <a href="CHANGELOG.md">Changelog</a> ·
  <a href="#screenshots">Screenshots</a> ·
  <a href="#features">Features</a> ·
  <a href="#build-from-source">Build from Source</a> ·
  <a href="#roadmap">Roadmap</a> ·
  <a href="LICENSE">MIT License</a>
</p>

---

**BerryDock** is a lightweight, zero-dependency SwiftUI desktop app built specifically for modern macOS (Apple Silicon & Intel, macOS 14+) to manage rooted **BlackBerry 10 (QNX)** devices over Wi-Fi — without Windows PCs, legacy BlackBerry Link drivers, or typing long commands on the phone's physical keyboard.

## Screenshots

<p align="center">
  <img src="assets/screenshots/files.png" alt="BerryDock File Manager" width="100%" />
</p>

<table>
  <tr>
    <td width="50%">
      <strong>App Center (Installed Apps &amp; Process Control)</strong><br/>
      <img src="assets/screenshots/apps.png" alt="BerryDock App Center" />
    </td>
    <td width="50%">
      <strong>BerryCore qpkg Package Store</strong><br/>
      <img src="assets/screenshots/qpkg.png" alt="BerryDock qpkg Store" />
    </td>
  </tr>
  <tr>
    <td width="50%">
      <strong>Interactive PTY Terminal &amp; Terminal.app Launcher</strong><br/>
      <img src="assets/screenshots/terminal.png" alt="BerryDock Interactive Terminal" />
    </td>
    <td width="50%">
      <strong>Device Status, NVRAM Backup &amp; AutoRoot Flags</strong><br/>
      <img src="assets/screenshots/device.png" alt="BerryDock Device and AutoRoot" />
    </td>
  </tr>
</table>

<details>
  <summary><strong>Bilingual Settings UI (English / 简体中文 live switch)</strong></summary>
  <br/>
  <img src="assets/screenshots/settings-zh.png" alt="BerryDock Bilingual Settings" width="100%" />
</details>

## Features

- **Zero-Friction BB10 SSH Engine**
  - Built-in `Network.framework` loopback bridge (`LocalNetworkBridge`) for clean macOS Local Network privacy attribution.
  - Pre-configured legacy cipher/KEX negotiation compatible with BB10's `OpenSSH_6.2 QNX_Secure_Shell` (`diffie-hellman-group14-sha1`, `aes128-ctr`, `hmac-sha1`) plus `ControlMaster` connection multiplexing for snappy clicks.
  - One-click **Speed Up SSH (`UseDNS no`)** optimizer with `sshd -t` syntax validation and graceful `SIGHUP` reload.
  - Automatic detection of any BB10 device model, model number, and OS version via `/pps/services/deviceproperties` and `/pps/services/hw_info/inventory`.

- **File Manager + Online Text Editor + Mac Preview**
  - Full-filesystem browsing with quick bookmarks (`Shared`, `Downloads`, `Documents`, `Photos`, `BerryCore`, `NVRAM Backups`, `/var/rootdata`, `/`).
  - Drag-and-drop uploads from Finder, multi-file downloads with real-time progress & cancel, mkdir, rename, and delete with core-file safety warnings.
  - **Built-in Remote Text Editor (`⌘S`)** for editing `.sh`, `.conf`, `.profile`, `sshd_config`, `stop.services`, `.json`, etc. directly from Mac.
  - **Mac Preview** for photos/PDFs/media and **Remote Unzip** directly on the device.

- **App Center & Process Control**
  - **Installed Apps**: Scans `/apps/*/META-INF/MANIFEST.MF` and `/proc` to list Native & Android apps with live running indicators; supports remote **Launch** (via `/pps/services/launcher/control`), **Force Stop**, **Open Data Folder**, and **PPS Uninstall** — while locking critical root/system components (`sys.appworld`, `sys.smartcard`, `com.example.Term49`, etc.).
  - **Unsigned `.bar` Installer**: Drag-and-drop manual `.bar` installation directly via native BB10 PPS (`/pps/system/installer/upd/current`), plus AutoRoot `.zip` system addon installation and 1-click **BerryCore** offline deployment.
  - **Live QNX Process Manager**: Inspect running processes and terminate/kill hung tasks.

- **BerryCore `qpkg` Package Store**
  - Graphical browser for the [sw7ft/BerryCore](https://github.com/sw7ft/BerryCore) port catalog (`Featured`, `All Ports`, `Installed`, `Bundled Tools`) with category filters, search, 1-click install/remove/update, and live streaming logs.

- **Interactive PTY Terminal & Native `Terminal.app` Launcher**
  - Embedded persistent PTY SSH session (`openpty` + `ssh -tt`) with persistent `cd`, `↑`/`↓` command history, `Ctrl+C`/`Ctrl+D`, automatic BerryCore `bash` + `env.sh` loading, and anti-pager guard (prevents `less`/`qpkg ports` from freezing at `(END)`).
  - One-click **Open in Terminal.app** for full-screen TUI tools (`vim`, `nano`, `mc`, `top`, `bcllm`).

- **Device & AutoRoot Management**
  - Storage overview (`df`), 1-click **NVRAM baseband backup** pull to Mac, visual **AutoRoot flag toggles** (`use.root`, `use.sshd`, `use.berrycore`, `backup.nvram`, `run.silent`), `/var/rootdata/stop.services` editor, and native QNX `shutdown -f -S reboot`.

- **App Settings & Live Bilingual UI (EN / 简体中文)**
  - Real-time language switching (`Follow System` / `English` / `简体中文`) with zero restart, persistent defaults, and standard `⌘,` Settings shortcut.

## Requirements

- **Mac**: macOS 14.0+ (Apple Silicon or Intel) with Xcode Command Line Tools (`xcode-select --install`). No full Xcode or Homebrew required.
- **Device**: Any BlackBerry 10 device rooted with [bb10.root.sx](https://bb10.root.sx/blog) AutoRoot (`use.sshd` enabled) on the same Wi-Fi network as your Mac.

## Build from Source

```bash
git clone https://github.com/ZhouYou528/BerryDock.git
cd BerryDock
chmod +x build.sh
./build.sh
open build/BerryDock.app
```

> On first launch, allow macOS **Local Network** access when prompted so BerryDock can reach your BlackBerry 10 device on LAN.

## Project Layout

```text
BerryDock/
├── Sources/
│   ├── BerryDockApp.swift         # App entry, window & Settings shortcut (⌘,)
│   ├── Models.swift               # Data models, AppSettings, bilingual enums
│   ├── LocalNetworkBridge.swift   # Network.framework loopback TCP bridge
│   ├── SSHService.swift           # Legacy BB10 SSH engine, transfers, PPS & parsers
│   ├── InteractiveTerminal.swift  # Persistent openpty SSH session & Terminal.app launcher
│   ├── AppState.swift             # Central @MainActor state & async actions
│   ├── Views.swift                # Main layout, File Manager, Installer, Device & Root
│   ├── ExtraViews.swift           # Text Editor, App Center, qpkg Store, PTY Terminal
│   └── SettingsView.swift         # Bilingual App Settings & About
├── Resources/Info.plist           # macOS app bundle metadata
├── scripts/make_icon.swift        # Pure CoreGraphics vector generator for AppIcon.icns
└── build.sh                       # One-command compile & ad-hoc sign script
```

## Roadmap

- [ ] **Dual-Mode Device Lifecycle (Unrooted → Rooted)**: Connect unrooted BB10 devices out of the box via Wi-Fi Developer Mode (`https://<ip>:443/cgi-bin/*`) and SMB file sharing.
- [ ] **Guided Root Center**: Built-in USB BootROM hardware detector, visual `patch.txt` builder, firmware packer, and step-by-step flasher / recovery guide for all BB10 models.
- [ ] **Release `.dmg` Packaging**: Notarized/universal macOS builds for one-click download.

## License

Released under the [MIT License](LICENSE).
