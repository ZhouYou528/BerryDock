# Changelog

All notable changes to **BerryDock** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Planned
- Dual-mode device lifecycle (Unrooted Wi-Fi Developer Mode + SMB → Rooted SSH Workbench)
- Visual **Root Center** with built-in USB BootROM hardware detection, `patch.txt` builder, firmware packer, and step-by-step flasher/recovery guide for all BlackBerry 10 devices

---

## [2.1.0] - 2026-12-25

### Added
- **App Settings (`SettingsView`, shortcut `⌘,`)**: Centralized persistent preferences for interface language, default SSH host/port/user/key, auto-connect on launch, default remote startup folder, terminal BerryCore auto-loading, post-install temp cleanup, local BerryCore & NVRAM backup directories, app reveal in Finder, and reset to defaults.
- **Full Bilingual UI (English & 简体中文)**: Instant live language switching (`Follow System` / `English` / `简体中文`) across every view, sidebar item, alert, toast, and window title with zero restart, plus a quick `EN / 中文` toggle button in the top toolbar.
- **Anti-Pager Guard in Embedded Terminal**: Automatically sets `PAGER=cat`, `GIT_PAGER=cat`, `MANPAGER=cat`, and wraps `qpkg` read-only listing commands and `less`/`more` inside the embedded bash session so commands like `qpkg ports` never lock up at `(END)`. Added a `Quit Pager (q)` toolbar button as an extra safeguard.

### Fixed
- Upgraded the embedded bash prompt to `root@bb10:<cwd>#` for clear directory tracking across persistent `cd` commands.
- Prevented stale `LocalNetworkBridge` transport errors from leaking into non-255 remote command stderr output.

---

## [2.0.0] - 2026-12-25

### Added
- **Universal BlackBerry 10 Branding & Icon**: Redesigned `AppIcon.icns` (reproducible CoreGraphics vector generator in `scripts/make_icon.swift`) representing all BB10 models, plus automatic hardware model, model number, and BB10 OS detection via `/pps/services/deviceproperties` and `/pps/services/hw_info/inventory`.
- **Interactive PTY Terminal (`InteractiveTerminalSession`)**: True persistent `openpty` + `ssh -tt` shell inside BerryDock with `↑`/`↓` command history, `Ctrl+C`/`Ctrl+D`, quick command pills, and one-click **Open in Terminal.app** for full-screen TUIs (`vim`, `nano`, `mc`, `top`, `bcllm`).
- **App Center & Live Process Control**:
  - Scans `/apps/*/META-INF/MANIFEST.MF` and QNX `/proc` (`pidin`) to list installed Native and Android apps with live running status.
  - Supports remote **Launch** (`/pps/services/launcher/control`), **Force Stop**, **Open Data Folder**, and **PPS Uninstall** while locking core/root components (`sys.appworld`, `sys.smartcard`, `com.example.Term49`, etc.).
  - Dedicated live QNX process monitor with search and SIGTERM/SIGKILL controls.
- **BerryCore `qpkg` Package Store**: Visual browser for the `sw7ft/BerryCore` catalog (`Featured`, `All Ports`, `Installed`, `Bundled Tools`) with category filter, search, 1-click install/remove/update, and live streaming logs.
- **File Manager Enhancements**: Built-in **Remote Text Editor (`⌘S`)**, **Mac Quick Preview** for media/PDFs, and **Remote `.zip` Extraction**.

### Fixed
- Replaced non-existent Linux `reboot` command with native BB10 QNX `shutdown -f -S reboot` (with full `LD_LIBRARY_PATH` and detached `on -d` execution).
- Eliminated `head -n 1` dependency in BerryCore installer & presets for stock BB10 QNX systems where `head` is not present pre-BerryCore.

---

## [1.0.0] - 2026-12-25

### Added
- Initial native macOS SwiftUI release for rooted BlackBerry 10 devices over Wi-Fi SSH.
- `LocalNetworkBridge` (`Network.framework` loopback proxy) solving macOS Local Network privacy attribution for child `/usr/bin/ssh` processes.
- Legacy BB10 `OpenSSH_6.2` algorithm negotiation (`diffie-hellman-group14-sha1`, `aes128-ctr`, `hmac-sha1`) with `ControlMaster` connection multiplexing.
- Drag-and-drop File Manager with chunked upload/download progress and cancellation.
- Unsigned `.bar` installer using native BB10 PPS jobs (`/pps/system/installer/upd/current`), AutoRoot `.zip` addon installer, and 1-click BerryCore offline installer.
- Device & AutoRoot dashboard: storage overview, 1-click NVRAM baseband backup pull, AutoRoot flag toggles (`/var/rootdata/use.*`), `/var/rootdata/stop.services` editor, and 1-click `UseDNS no` SSH accelerator.
