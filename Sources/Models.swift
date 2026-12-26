import Foundation

enum AppLanguage: String, CaseIterable, Identifiable, Codable {
    case system = "system"
    case zh = "zh"
    case en = "en"

    var id: String { rawValue }

    var resolvesToEnglish: Bool {
        switch self {
        case .en: return true
        case .zh: return false
        case .system:
            let pref = Locale.preferredLanguages.first?.lowercased() ?? "en"
            return !pref.hasPrefix("zh")
        }
    }

    func displayName(en: Bool) -> String {
        switch self {
        case .system: return en ? "Follow System" : "跟随系统"
        case .zh: return "简体中文"
        case .en: return "English"
        }
    }
}

struct AppSettings: Codable, Equatable {
    var language: AppLanguage = .system
    var autoConnectOnLaunch: Bool = true
    var defaultRemotePath: String = "/accounts/1000/shared"
    var autoLoadBerryCoreEnv: Bool = true
    var autoCleanupBar: Bool = true
    var autoCleanupBerryCoreZip: Bool = true
    var berryCoreFolderPath: String = AppSettings.detectDefaultBerryCoreFolder()
    var defaultBackupFolder: String = AppSettings.detectDefaultBackupFolder()

    static func detectDefaultBerryCoreFolder() -> String {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        let appParent = Bundle.main.bundleURL.deletingLastPathComponent().path
        let candidates = [
            "\(appParent)/05-BerryCore",
            "\(appParent)/BerryCore",
            "\(home)/Downloads/BerryCore"
        ]
        return candidates.first(where: { fm.fileExists(atPath: $0) }) ?? "\(home)/Downloads"
    }

    static func detectDefaultBackupFolder() -> String {
        let fm = FileManager.default
        let appParent = Bundle.main.bundleURL.deletingLastPathComponent().path
        if fm.isWritableFile(atPath: appParent) {
            return appParent
        }
        return fm.homeDirectoryForCurrentUser.appendingPathComponent("Downloads").path
    }

    static func load() -> AppSettings {
        if let data = UserDefaults.standard.data(forKey: "BerryDock.AppSettings"),
           let s = try? JSONDecoder().decode(AppSettings.self, from: data) {
            return s
        }
        return AppSettings()
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: "BerryDock.AppSettings")
        }
    }
}

struct SSHConfig: Codable, Equatable {
    var host: String
    var port: Int
    var user: String
    var keyPath: String

    static var defaultConfig: SSHConfig {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        let appParent = Bundle.main.bundleURL.deletingLastPathComponent().path
        let candidates = [
            "\(appParent)/03-Mac-Root-Toolkit/id_rsa4x",
            "\(appParent)/id_rsa4x",
            "\(home)/.ssh/id_rsa4x",
            "\(home)/.ssh/id_rsa"
        ]
        let defaultKey = candidates.first(where: { fm.fileExists(atPath: $0) }) ?? "\(home)/.ssh/id_rsa4x"
        return SSHConfig(
            host: "192.168.1.100",
            port: 22,
            user: "root",
            keyPath: defaultKey
        )
    }

    static func load() -> SSHConfig {
        if let data = UserDefaults.standard.data(forKey: "BerryDock.SSHConfig"),
           let cfg = try? JSONDecoder().decode(SSHConfig.self, from: data) {
            return cfg
        }
        return .defaultConfig
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: "BerryDock.SSHConfig")
        }
    }
}

struct RemoteItem: Identifiable, Hashable {
    let id: String
    let name: String
    let fullPath: String
    let permissions: String
    let owner: String
    let group: String
    let size: Int64
    let modified: String
    let isDirectory: Bool
    let isSymlink: Bool
    let symlinkTarget: String?

    var isBarFile: Bool {
        !isDirectory && name.lowercased().hasSuffix(".bar")
    }

    var isZipFile: Bool {
        !isDirectory && name.lowercased().hasSuffix(".zip")
    }

    var isEditableTextFile: Bool {
        guard !isDirectory else { return false }
        let lower = name.lowercased()
        let ext = (lower as NSString).pathExtension
        let textExts: Set<String> = [
            "txt", "md", "sh", "zsh", "bash", "ksh", "py", "js", "ts", "json",
            "xml", "html", "htm", "css", "cfg", "conf", "config", "ini", "yaml", "yml",
            "log", "services", "list", "csv", "c", "h", "cpp", "mk", "makefile",
            "properties", "manifest", "mf", "rc", "env", "profile"
        ]
        if textExts.contains(ext) { return true }
        let knownNames: Set<String> = [
            "sshd_config", "stop.services", "authorized_keys", "authorized_keys2",
            ".profile", ".bashrc", ".zshrc", ".term48rc", "version", "catalog",
            "packages", "featured", "installed", "makefile", "readme"
        ]
        if knownNames.contains(lower) { return true }
        if lower.hasPrefix(".") && size < 128_000 { return true }
        return false
    }

    var isPreviewableOnMac: Bool {
        guard !isDirectory else { return false }
        let ext = (name as NSString).pathExtension.lowercased()
        let previewExts: Set<String> = [
            "png", "jpg", "jpeg", "gif", "webp", "bmp", "heic", "svg",
            "pdf", "mp3", "m4a", "wav", "flac", "mp4", "mov", "mkv", "html", "htm"
        ]
        return previewExts.contains(ext)
    }

    var isProtectedRootFile: Bool {
        let protected = [
            "/var/rootdata/installer",
            "/var/rootdata/Term49.bar",
            "/var/rootdata/use.root",
            "/var/rootdata/use.sshd",
            "/var/rootdata/use.berrycore",
            "/var/rootdata/backup.nvram",
            "/var/rootdata/run.silent",
            "/var/rootdata/stop.services",
            "/var/rootdata/trust.lock"
        ]
        return protected.contains(fullPath)
    }

    var formattedSize: String {
        if isDirectory { return "--" }
        return ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }

    var iconName: String {
        if isDirectory { return "folder.fill" }
        if isSymlink { return "link" }
        let ext = (name as NSString).pathExtension.lowercased()
        switch ext {
        case "bar": return "shippingbox.fill"
        case "zip", "7z", "tar", "gz", "rar": return "doc.zipper"
        case "sh": return "terminal.fill"
        case "png", "jpg", "jpeg", "gif", "webp": return "photo.fill"
        case "mp3", "m4a", "flac", "wav": return "music.note"
        case "mp4", "mkv", "mov": return "film.fill"
        case "pdf", "txt", "md", "log", "cfg", "ini", "xml", "conf", "json", "services": return "doc.text.fill"
        default: return isEditableTextFile ? "doc.text.fill" : "doc.fill"
        }
    }
}

struct Bookmark: Identifiable {
    let id = UUID()
    let titleZh: String
    let titleEn: String
    let path: String
    let icon: String

    func title(en: Bool) -> String { en ? titleEn : titleZh }

    static let presets: [Bookmark] = [
        Bookmark(titleZh: "共享目录", titleEn: "Shared", path: "/accounts/1000/shared", icon: "iphone"),
        Bookmark(titleZh: "下载", titleEn: "Downloads", path: "/accounts/1000/shared/downloads", icon: "arrow.down.circle"),
        Bookmark(titleZh: "文档", titleEn: "Documents", path: "/accounts/1000/shared/documents", icon: "doc.on.doc"),
        Bookmark(titleZh: "照片", titleEn: "Photos", path: "/accounts/1000/shared/photos", icon: "photo"),
        Bookmark(titleZh: "BerryCore", titleEn: "BerryCore", path: "/accounts/1000/shared/misc/berrycore", icon: "cube.box"),
        Bookmark(titleZh: "NVRAM 备份", titleEn: "NVRAM Backups", path: "/accounts/1000/shared/downloads/nvram", icon: "externaldrive.badge.checkmark"),
        Bookmark(titleZh: "Root 目录", titleEn: "Root Data", path: "/var/rootdata", icon: "wrench.and.screwdriver"),
        Bookmark(titleZh: "系统根 /", titleEn: "System Root /", path: "/", icon: "internaldrive")
    ]
}

enum TransferDirection: String {
    case upload = "上传"
    case download = "下载"

    func title(en: Bool) -> String {
        switch self {
        case .upload: return en ? "Upload" : "上传"
        case .download: return en ? "Download" : "下载"
        }
    }
}

struct TransferRecord: Identifiable {
    let id = UUID()
    let fileName: String
    let direction: TransferDirection
    let remotePath: String
    var bytesDone: Int64 = 0
    var totalBytes: Int64 = 0
    var speedBytesPerSec: Double = 0
    var statusText: String = "..."
    var isCompleted: Bool = false
    var isFailed: Bool = false

    var progress: Double {
        guard totalBytes > 0 else { return isCompleted ? 1.0 : 0.0 }
        return min(1.0, Double(bytesDone) / Double(totalBytes))
    }

    var speedFormatted: String {
        if speedBytesPerSec <= 0 { return "" }
        return ByteCountFormatter.string(fromByteCount: Int64(speedBytesPerSec), countStyle: .file) + "/s"
    }
}

enum BarInstallStage: String {
    case queued = "queued"
    case uploading = "uploading"
    case triggering = "triggering"
    case installing = "installing"
    case cleaning = "cleaning"
    case succeeded = "succeeded"
    case failed = "failed"

    func title(en: Bool) -> String {
        switch self {
        case .queued: return en ? "Queued" : "排队中"
        case .uploading: return en ? "Uploading to device..." : "正在上传到手机..."
        case .triggering: return en ? "Submitting to system installer..." : "正在提交系统安装器..."
        case .installing: return en ? "Installing on device..." : "系统正在解压安装..."
        case .cleaning: return en ? "Cleaning temporary package..." : "正在清理临时安装包..."
        case .succeeded: return en ? "Installed" : "安装成功"
        case .failed: return en ? "Failed" : "安装失败"
        }
    }
}

struct BarInstallRecord: Identifiable {
    let id = UUID()
    let fileName: String
    let localURL: URL
    var stage: BarInstallStage = .queued
    var uploadProgress: Double = 0
    var speedText: String = ""
    var detail: String = ""
    var isFinished: Bool { stage == .succeeded || stage == .failed }
}

struct InstalledApp: Identifiable, Hashable {
    let id: String
    let packageName: String
    let packageId: String
    let displayName: String
    let version: String
    let entryPointType: String
    let hasDataDir: Bool
    let runningPIDs: [Int]

    var appDir: String { "/apps/\(id)" }
    var dataDir: String { "/accounts/1000/appdata/\(id)" }
    var isRunning: Bool { !runningPIDs.isEmpty }

    var isAndroid: Bool {
        packageId.hasPrefix("andr") ||
        entryPointType.lowercased().contains("android") ||
        packageName.lowercased().contains("android")
    }

    var isSystem: Bool {
        packageName.hasPrefix("sys.") || packageName.hasPrefix("com.rim.") || packageName.hasPrefix("com.qnx.")
    }

    var isProtectedRootCore: Bool {
        let protectedPrefixes = [
            "sys.appworld",
            "sys.smartcard",
            "sys.android",
            "com.example.Term49",
            "sys.navigator",
            "sys.settings",
            "sys.phone",
            "sys.pim"
        ]
        return protectedPrefixes.contains(where: { packageName == $0 || packageName.hasPrefix($0 + ".") })
    }

    func kindLabel(en: Bool) -> String {
        if isProtectedRootCore { return en ? "Core" : "核心" }
        if isAndroid { return "Android" }
        if isSystem { return en ? "System" : "系统" }
        return en ? "Native" : "原生"
    }
}

struct RunningProcess: Identifiable, Hashable {
    let id: Int
    let pid: Int
    let user: String
    let name: String
    let cmdline: String

    var isProtectedSystem: Bool {
        pid <= 10 || ["procnto", "slogger2", "pps", "sshd", "launcher", "screen"].contains(name)
    }
}

struct QpkgPackage: Identifiable, Hashable {
    var id: String { name }
    let name: String
    let category: String
    let version: String
    let size: String
    let description: String
    let zipFile: String
    let replaces: String
    var isFeatured: Bool
    var isInstalled: Bool
    var installedVersion: String?
}

struct BundledToolInfo: Identifiable, Hashable {
    var id: String { name }
    let name: String
    let category: String
    let description: String
}

enum AppCenterSubTab: String, CaseIterable, Identifiable {
    case installed
    case installer
    case processes

    var id: String { rawValue }

    func title(en: Bool) -> String {
        switch self {
        case .installed: return en ? "Installed Apps" : "已安装应用"
        case .installer: return en ? "Install (.bar / BerryCore)" : "安装 (.bar / BerryCore)"
        case .processes: return en ? "Processes" : "运行进程"
        }
    }
}

enum AppListFilter: String, CaseIterable, Identifiable {
    case user
    case running
    case all
    case android
    case system

    var id: String { rawValue }

    func title(en: Bool) -> String {
        switch self {
        case .user: return en ? "User Apps" : "第三方应用"
        case .running: return en ? "Running" : "运行中"
        case .all: return en ? "All" : "全部"
        case .android: return "Android"
        case .system: return en ? "System" : "系统组件"
        }
    }
}

enum QpkgFilterMode: String, CaseIterable, Identifiable {
    case featured
    case all
    case installed
    case bundled

    var id: String { rawValue }

    func title(en: Bool) -> String {
        switch self {
        case .featured: return en ? "Featured" : "精选推荐"
        case .all: return en ? "All Ports" : "全部仓库"
        case .installed: return en ? "Installed" : "已安装扩展"
        case .bundled: return en ? "Bundled Tools" : "内置工具"
        }
    }
}

struct RootFlags: Equatable {
    var useRoot: Bool = true
    var useSshd: Bool = true
    var useBerryCore: Bool = false
    var backupNvram: Bool = true
    var runSilent: Bool = false
    var trustLock: Bool = false
}

struct DiskUsageItem: Identifiable {
    let id = UUID()
    let filesystem: String
    let size: String
    let used: String
    let avail: String
    let capacityPercent: Double
    let mountPoint: String
}

struct ConsoleEntry: Identifiable {
    let id = UUID()
    let timestamp: Date
    let command: String
    let output: String
    let exitCode: Int32
}

enum SidebarTab: String, CaseIterable, Identifiable {
    case files
    case apps
    case qpkg
    case device
    case terminal
    case settings

    var id: String { rawValue }

    func title(en: Bool) -> String {
        switch self {
        case .files: return en ? "Files" : "文件管理"
        case .apps: return en ? "Apps" : "应用中心"
        case .qpkg: return en ? "qpkg Store" : "qpkg 商店"
        case .device: return en ? "Device & Root" : "设备与 Root"
        case .terminal: return en ? "Terminal" : "交互终端"
        case .settings: return en ? "Settings" : "设置"
        }
    }

    var icon: String {
        switch self {
        case .files: return "folder.fill"
        case .apps: return "shippingbox.fill"
        case .qpkg: return "cube.box.fill"
        case .device: return "cpu.fill"
        case .terminal: return "terminal.fill"
        case .settings: return "gearshape.fill"
        }
    }
}
