import Foundation
import SwiftUI
import AppKit

@MainActor
final class AppState: ObservableObject {
    @Published var config: SSHConfig = SSHConfig.load()
    @Published var settings: AppSettings = AppSettings.load()
    @Published var selectedTab: SidebarTab = .files

    var isEnglish: Bool { settings.language.resolvesToEnglish }

    func tr(_ zh: String, _ en: String) -> String {
        isEnglish ? en : zh
    }

    init() {
        let s = AppSettings.load()
        self.settings = s
        self.currentPath = s.defaultRemotePath
        self.editablePath = s.defaultRemotePath
        self.autoCleanupBar = s.autoCleanupBar
        self.autoCleanupBerryCoreZip = s.autoCleanupBerryCoreZip
        self.berryCoreFolderPath = s.berryCoreFolderPath
        self.useBerryCoreEnvInConsole = s.autoLoadBerryCoreEnv
        self.connectionStatusText = s.language.resolvesToEnglish ? "Disconnected" : "未连接"
        self.deviceModelName = s.language.resolvesToEnglish ? "BlackBerry 10 Device" : "BlackBerry 10 设备"
    }

    func saveSettings() {
        settings.autoCleanupBar = autoCleanupBar
        settings.autoCleanupBerryCoreZip = autoCleanupBerryCoreZip
        settings.berryCoreFolderPath = berryCoreFolderPath
        settings.autoLoadBerryCoreEnv = useBerryCoreEnvInConsole
        settings.save()
        updateWindowTitles()
    }

    func setLanguage(_ lang: AppLanguage) {
        settings.language = lang
        settings.save()
        if !isConnected && !isConnecting {
            connectionStatusText = tr("未连接", "Disconnected")
        }
        if deviceModelName == "BlackBerry 10 设备" || deviceModelName == "BlackBerry 10 Device" {
            deviceModelName = tr("BlackBerry 10 设备", "BlackBerry 10 Device")
        }
        updateWindowTitles()
    }

    func updateWindowTitles() {
        let title = tr("BerryDock — BlackBerry 10 设备管理器", "BerryDock — BlackBerry 10 Device Manager")
        for win in NSApp.windows where win.isVisible || win.title.contains("BerryDock") {
            win.title = title
        }
    }

    func resetAllSettings() {
        let fresh = AppSettings()
        settings = fresh
        autoCleanupBar = fresh.autoCleanupBar
        autoCleanupBerryCoreZip = fresh.autoCleanupBerryCoreZip
        berryCoreFolderPath = fresh.berryCoreFolderPath
        useBerryCoreEnvInConsole = fresh.autoLoadBerryCoreEnv
        config = SSHConfig.defaultConfig
        config.save()
        fresh.save()
        updateWindowTitles()
        showToast(tr("已恢复默认设置", "Settings reset to defaults"))
    }

    // Connection status
    @Published var isConnected: Bool = false
    @Published var isConnecting: Bool = false
    @Published var connectionStatusText: String = "未连接"
    @Published var deviceModelName: String = "BlackBerry 10 设备"
    @Published var deviceSummary: String = ""

    // File manager
    @Published var currentPath: String = "/accounts/1000/shared"
    @Published var editablePath: String = "/accounts/1000/shared"
    @Published var items: [RemoteItem] = []
    @Published var isLoadingFiles: Bool = false
    @Published var searchText: String = ""
    @Published var selectedItemIDs: Set<String> = []
    @Published var fileError: String? = nil

    // Transfers
    @Published var transfers: [TransferRecord] = []
    private var cancelFlags: [UUID: CancelFlag] = [:]

    // .bar & addon & BerryCore installer
    @Published var barJobs: [BarInstallRecord] = []
    @Published var autoCleanupBar: Bool = true
    @Published var isInstallingAddon: Bool = false
    @Published var addonInstallLog: String = ""

    @Published var isBerryCoreInstalled: Bool = false
    @Published var berryCoreVersion: String = ""
    @Published var isInstallingBerryCore: Bool = false
    @Published var berryCoreStage: String = ""
    @Published var berryCoreUploadProgress: Double = 0
    @Published var berryCoreSpeedText: String = ""
    @Published var berryCoreLog: String = ""
    @Published var autoCleanupBerryCoreZip: Bool = true
    @Published var berryCoreFolderPath: String = {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        let appParent = Bundle.main.bundleURL.deletingLastPathComponent().path
        let candidates = [
            "\(appParent)/05-BerryCore",
            "\(appParent)/BerryCore",
            "\(home)/Downloads/BerryCore"
        ]
        return candidates.first(where: { fm.fileExists(atPath: $0) }) ?? "\(home)/Downloads"
    }()
    private var berryCoreCancelFlag: CancelFlag?

    // Device & Root settings
    @Published var diskUsages: [DiskUsageItem] = []
    @Published var nvramFiles: [String] = []
    @Published var rootFlags: RootFlags = RootFlags()
    @Published var stopServicesText: String = ""
    @Published var isSshFastEnabled: Bool = false
    @Published var isOptimizingSsh: Bool = false
    @Published var isSavingStopServices: Bool = false
    @Published var isBackingUpNvram: Bool = false
    @Published var isLoadingDevice: Bool = false
    @Published var deviceToast: String? = nil

    // Console / Interactive Terminal
    let terminalSession = InteractiveTerminalSession()
    @Published var consoleEntries: [ConsoleEntry] = []
    @Published var consoleInput: String = ""
    @Published var useBerryCoreEnvInConsole: Bool = true
    @Published var isRunningCommand: Bool = false
    @Published var terminalInput: String = ""
    @Published var terminalHistory: [String] = []
    @Published var terminalHistoryIndex: Int = -1

    // Remote Text Editor (Module C)
    @Published var showFileEditorSheet: Bool = false
    @Published var editingRemotePath: String = ""
    @Published var editingFileName: String = ""
    @Published var editingContent: String = ""
    @Published var editingOriginalContent: String = ""
    @Published var isLoadingEditor: Bool = false
    @Published var isSavingEditor: Bool = false
    @Published var isPreviewingFile: Bool = false

    // App Center & Processes (Module B)
    @Published var appCenterTab: AppCenterSubTab = .installed
    @Published var installedApps: [InstalledApp] = []
    @Published var appSearchText: String = ""
    @Published var appFilter: AppListFilter = .user
    @Published var isLoadingApps: Bool = false
    @Published var uninstallingPackageId: String? = nil
    @Published var pendingUninstallApp: InstalledApp? = nil
    @Published var showUninstallConfirm: Bool = false
    @Published var runningProcesses: [RunningProcess] = []
    @Published var processSearchText: String = ""

    // BerryCore qpkg Graphical Store (Module D)
    @Published var qpkgPackages: [QpkgPackage] = []
    @Published var qpkgBundledTools: [BundledToolInfo] = []
    @Published var qpkgSearchText: String = ""
    @Published var qpkgFilterMode: QpkgFilterMode = .featured
    @Published var qpkgSelectedCategory: String = "__ALL__"
    @Published var isLoadingQpkg: Bool = false
    @Published var isRunningQpkgAction: Bool = false
    @Published var qpkgActionTitle: String = ""
    @Published var qpkgActionLog: String = ""
    @Published var showQpkgLogPanel: Bool = false
    private var qpkgCancelFlag: CancelFlag?

    // Global banner
    @Published var toastMessage: String? = nil
    @Published var toastIsError: Bool = false

    // UI transient states (stored here to avoid SwiftUIMacros dependency in CLT builds)
    @Published var showTransfersPopover: Bool = false
    @Published var isFileDropTargeted: Bool = false
    @Published var showNewFolderSheet: Bool = false
    @Published var newFolderName: String = ""
    @Published var renamingItem: RemoteItem? = nil
    @Published var renameText: String = ""
    @Published var pendingDeleteItems: [RemoteItem] = []
    @Published var showDeleteConfirm: Bool = false
    @Published var isBarDropTargeted: Bool = false
    @Published var showRebootConfirm: Bool = false
    @Published var showSshDisableConfirm: Bool = false
    @Published var showResetSettingsConfirm: Bool = false

    var filteredItems: [RemoteItem] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return items }
        return items.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }

    var activeTransferCount: Int {
        transfers.filter { !$0.isCompleted && !$0.isFailed }.count
    }

    var filteredInstalledApps: [InstalledApp] {
        var list = installedApps
        switch appFilter {
        case .user:
            list = list.filter { !$0.isSystem }
        case .running:
            list = list.filter { $0.isRunning }
        case .android:
            list = list.filter { $0.isAndroid }
        case .system:
            list = list.filter { $0.isSystem }
        case .all:
            break
        }
        let q = appSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return list }
        return list.filter {
            $0.displayName.localizedCaseInsensitiveContains(q) ||
            $0.packageName.localizedCaseInsensitiveContains(q) ||
            $0.id.localizedCaseInsensitiveContains(q)
        }
    }

    var filteredProcesses: [RunningProcess] {
        let q = processSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return runningProcesses }
        return runningProcesses.filter {
            $0.name.localizedCaseInsensitiveContains(q) ||
            $0.cmdline.localizedCaseInsensitiveContains(q) ||
            $0.user.localizedCaseInsensitiveContains(q) ||
            String($0.pid).contains(q)
        }
    }

    var qpkgCategories: [String] {
        let cats = Set(qpkgPackages.map(\.category)).sorted()
        return ["__ALL__"] + cats
    }

    var filteredQpkgPackages: [QpkgPackage] {
        var list = qpkgPackages
        switch qpkgFilterMode {
        case .featured:
            list = list.filter { $0.isFeatured }
        case .installed:
            list = list.filter { $0.isInstalled }
        case .all, .bundled:
            break
        }
        if qpkgSelectedCategory != "__ALL__" && qpkgFilterMode != .bundled {
            list = list.filter { $0.category == qpkgSelectedCategory }
        }
        let q = qpkgSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return list }
        return list.filter {
            $0.name.localizedCaseInsensitiveContains(q) ||
            $0.description.localizedCaseInsensitiveContains(q) ||
            $0.category.localizedCaseInsensitiveContains(q)
        }
    }

    var filteredBundledTools: [BundledToolInfo] {
        let q = qpkgSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return qpkgBundledTools }
        return qpkgBundledTools.filter {
            $0.name.localizedCaseInsensitiveContains(q) ||
            $0.description.localizedCaseInsensitiveContains(q) ||
            $0.category.localizedCaseInsensitiveContains(q)
        }
    }

    var hasUnsavedEditorChanges: Bool {
        editingContent != editingOriginalContent
    }

    func showToast(_ message: String, isError: Bool = false) {
        toastMessage = message
        toastIsError = isError
        let captured = message
        Task {
            try? await Task.sleep(nanoseconds: 4_500_000_000)
            if self.toastMessage == captured {
                self.toastMessage = nil
            }
        }
    }

    func saveConfig() {
        config.save()
    }

    // MARK: - Connection

    func connectAndLoad() async {
        saveConfig()
        SSHService.closeControlMaster(for: config)
        isConnecting = true
        connectionStatusText = tr("正在连接 \(config.host)...", "Connecting to \(config.host)...")
        fileError = nil

        do {
            let res = try await SSHService.run(
                config: config,
                remoteCommand: """
                echo BERRYDOCK_OK
                uname -sr
                cat /pps/services/deviceproperties /pps/services/hw_info/inventory 2>/dev/null | grep -iE '^(modelname|model_name|modelnumber|model_number|hardware_model|scmbundle|osversion):' || true
                """
            )
            if res.exitCode == 0 && res.stdout.contains("BERRYDOCK_OK") {
                isConnected = true
                isConnecting = false
                let lines = res.stdout.components(separatedBy: .newlines).filter { !$0.isEmpty }
                let osLine = lines.count > 1 ? lines[1] : "BlackBerry 10 QNX"
                var detectedModel = ""
                var detectedNumber = ""
                var detectedOS = ""
                for line in lines.dropFirst(2) {
                    guard let sep = line.range(of: "::") else { continue }
                    let key = String(line[..<sep.lowerBound]).trimmingCharacters(in: .whitespaces).lowercased()
                    let val = String(line[sep.upperBound...]).trimmingCharacters(in: .whitespaces)
                    guard !val.isEmpty else { continue }
                    if (key == "modelname" || key == "model_name" || key == "hardware_model"), val.count > detectedModel.count {
                        detectedModel = val
                    } else if (key == "modelnumber" || key == "model_number"), detectedNumber.isEmpty {
                        detectedNumber = val
                    } else if (key == "scmbundle" || key == "osversion"), detectedOS.isEmpty {
                        detectedOS = val
                    }
                }
                if !detectedModel.isEmpty && !detectedNumber.isEmpty {
                    deviceModelName = "\(detectedModel) (\(detectedNumber))"
                } else if !detectedModel.isEmpty {
                    deviceModelName = detectedModel
                } else if !detectedNumber.isEmpty {
                    deviceModelName = "BlackBerry 10 (\(detectedNumber))"
                } else {
                    deviceModelName = tr("BlackBerry 10 设备", "BlackBerry 10 Device")
                }
                deviceSummary = detectedOS.isEmpty ? osLine : "BB10 \(detectedOS) · \(osLine)"
                connectionStatusText = tr("已连接 (\(config.host))", "Connected (\(config.host))")
                showToast(tr("已通过 SSH 连接到 \(deviceModelName) (\(config.host))", "Connected via SSH to \(deviceModelName) (\(config.host))"))
                async let dirTask: Void = loadDirectory(currentPath)
                async let devTask: Void = loadDeviceInfo()
                _ = await (dirTask, devTask)
            } else {
                isConnected = false
                let err = res.stderr.isEmpty ? res.stdout : res.stderr
                connectionStatusText = tr("连接失败", "Connection failed")
                showToast(tr("连接失败：", "Connection failed: ") + err.trimmingCharacters(in: .whitespacesAndNewlines), isError: true)
            }
        } catch {
            isConnected = false
            connectionStatusText = tr("连接失败", "Connection failed")
            showToast(error.localizedDescription, isError: true)
        }
        isConnecting = false
    }

    // MARK: - File Manager

    func loadDirectory(_ path: String) async {
        let normalized = SSHService.normalizePath(path)
        isLoadingFiles = true
        fileError = nil
        do {
            let list = try await SSHService.listDirectory(config: config, path: normalized)
            currentPath = normalized
            editablePath = normalized
            items = list
            selectedItemIDs = []
            isConnected = true
        } catch {
            fileError = error.localizedDescription
            showToast(error.localizedDescription, isError: true)
        }
        isLoadingFiles = false
    }

    func goUp() async {
        await loadDirectory(SSHService.parentPath(of: currentPath))
    }

    func createFolder(name: String) async {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("/") else {
            showToast("文件夹名称无效", isError: true)
            return
        }
        let target = SSHService.joinPath(currentPath, trimmed)
        do {
            let res = try await SSHService.run(config: config, remoteCommand: "mkdir -p \(SSHService.shellQuote(target))")
            if res.exitCode != 0 {
                throw SSHError.commandFailed(res.exitCode, res.stderr)
            }
            showToast("已新建文件夹：\(trimmed)")
            await loadDirectory(currentPath)
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func renameItem(_ item: RemoteItem, to newName: String) async {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("/") else {
            showToast("新名称无效", isError: true)
            return
        }
        let target = SSHService.joinPath(SSHService.parentPath(of: item.fullPath), trimmed)
        do {
            let res = try await SSHService.run(
                config: config,
                remoteCommand: "mv \(SSHService.shellQuote(item.fullPath)) \(SSHService.shellQuote(target))"
            )
            if res.exitCode != 0 {
                throw SSHError.commandFailed(res.exitCode, res.stderr)
            }
            showToast("已重命名为：\(trimmed)")
            await loadDirectory(currentPath)
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func deleteItems(_ targets: [RemoteItem]) async {
        guard !targets.isEmpty else { return }
        let quotedPaths = targets.map { SSHService.shellQuote($0.fullPath) }.joined(separator: " ")
        do {
            let res = try await SSHService.run(config: config, remoteCommand: "rm -rf \(quotedPaths)")
            if res.exitCode != 0 {
                throw SSHError.commandFailed(res.exitCode, res.stderr)
            }
            showToast("已删除 \(targets.count) 个项目")
            await loadDirectory(currentPath)
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func uploadURLs(_ urls: [URL], toRemoteDir dir: String? = nil) {
        let destDir = dir ?? currentPath
        for url in urls {
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                showToast("暂不支持直接拖拽整个文件夹：\(url.lastPathComponent)，请先选内部文件或压缩为 zip", isError: true)
                continue
            }
            let remotePath = SSHService.joinPath(destDir, url.lastPathComponent)
            let totalSize = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value ?? 0
            let record = TransferRecord(
                fileName: url.lastPathComponent,
                direction: .upload,
                remotePath: remotePath,
                totalBytes: totalSize,
                statusText: "正在上传..."
            )
            let id = record.id
            let flag = CancelFlag()
            cancelFlags[id] = flag
            transfers.insert(record, at: 0)

            let cfg = config
            Task {
                do {
                    try await SSHService.uploadFile(
                        config: cfg,
                        localURL: url,
                        remotePath: remotePath,
                        chmod: "666",
                        cancelFlag: flag
                    ) { sent, total, speed in
                        Task { @MainActor in
                            if let idx = self.transfers.firstIndex(where: { $0.id == id }) {
                                self.transfers[idx].bytesDone = sent
                                self.transfers[idx].totalBytes = total
                                self.transfers[idx].speedBytesPerSec = speed
                                self.transfers[idx].statusText = "上传中 \(Int(self.transfers[idx].progress * 100))%"
                            }
                        }
                    }
                    if let idx = self.transfers.firstIndex(where: { $0.id == id }) {
                        self.transfers[idx].isCompleted = true
                        self.transfers[idx].statusText = "上传完成"
                    }
                    self.cancelFlags.removeValue(forKey: id)
                    self.showToast("上传完成：\(url.lastPathComponent)")
                    if self.currentPath == destDir {
                        await self.loadDirectory(destDir)
                    }
                } catch {
                    if let idx = self.transfers.firstIndex(where: { $0.id == id }) {
                        self.transfers[idx].isFailed = true
                        self.transfers[idx].statusText = error.localizedDescription
                    }
                    self.cancelFlags.removeValue(forKey: id)
                    self.showToast("上传失败：\(error.localizedDescription)", isError: true)
                }
            }
        }
    }

    func downloadItem(_ item: RemoteItem, toLocalURL localURL: URL) {
        let record = TransferRecord(
            fileName: item.name,
            direction: .download,
            remotePath: item.fullPath,
            totalBytes: item.size,
            statusText: "正在下载..."
        )
        let id = record.id
        let flag = CancelFlag()
        cancelFlags[id] = flag
        transfers.insert(record, at: 0)

        let cfg = config
        Task {
            do {
                try await SSHService.downloadFile(
                    config: cfg,
                    remotePath: item.fullPath,
                    localURL: localURL,
                    expectedSize: item.size,
                    cancelFlag: flag
                ) { received, total, speed in
                    Task { @MainActor in
                        if let idx = self.transfers.firstIndex(where: { $0.id == id }) {
                            self.transfers[idx].bytesDone = received
                            self.transfers[idx].totalBytes = total
                            self.transfers[idx].speedBytesPerSec = speed
                            self.transfers[idx].statusText = "下载中 \(Int(self.transfers[idx].progress * 100))%"
                        }
                    }
                }
                if let idx = self.transfers.firstIndex(where: { $0.id == id }) {
                    self.transfers[idx].isCompleted = true
                    self.transfers[idx].statusText = "下载完成"
                }
                self.cancelFlags.removeValue(forKey: id)
                self.showToast("已保存到：\(localURL.lastPathComponent)")
            } catch {
                if let idx = self.transfers.firstIndex(where: { $0.id == id }) {
                    self.transfers[idx].isFailed = true
                    self.transfers[idx].statusText = error.localizedDescription
                }
                self.cancelFlags.removeValue(forKey: id)
                self.showToast("下载失败：\(error.localizedDescription)", isError: true)
            }
        }
    }

    func cancelTransfer(_ id: UUID) {
        cancelFlags[id]?.cancel()
    }

    func clearFinishedTransfers() {
        transfers.removeAll { $0.isCompleted || $0.isFailed }
    }

    // MARK: - .bar Installer

    func enqueueBarInstalls(_ urls: [URL]) {
        let barURLs = urls.filter { $0.pathExtension.lowercased() == "bar" }
        guard !barURLs.isEmpty else {
            showToast("请选择或拖入后缀为 .bar 的黑莓应用包", isError: true)
            return
        }

        for url in barURLs {
            let job = BarInstallRecord(fileName: url.lastPathComponent, localURL: url)
            barJobs.insert(job, at: 0)
            let jobID = job.id
            let cleanup = autoCleanupBar
            let cfg = config

            Task {
                await self.runLocalBarInstall(jobID: jobID, localURL: url, config: cfg, autoCleanup: cleanup)
            }
        }
    }

    private func updateBarJob(_ id: UUID, _ mutate: (inout BarInstallRecord) -> Void) {
        if let idx = barJobs.firstIndex(where: { $0.id == id }) {
            mutate(&barJobs[idx])
        }
    }

    private func runLocalBarInstall(jobID: UUID, localURL: URL, config: SSHConfig, autoCleanup: Bool) async {
        let safeName = SSHService.sanitizeFileName(localURL.lastPathComponent)
        let shortToken = String(jobID.uuidString.prefix(8)).lowercased()
        let remoteBar = "/var/rootdata/bd_\(shortToken)_\(safeName)"
        let ppsJob = "/pps/system/installer/upd/current/job.bd_\(shortToken).bar"
        let flag = CancelFlag()

        updateBarJob(jobID) {
            $0.stage = .uploading
            $0.detail = "目标路径：\(remoteBar)"
        }

        do {
            try await SSHService.uploadFile(
                config: config,
                localURL: localURL,
                remotePath: remoteBar,
                chmod: "666",
                cancelFlag: flag
            ) { sent, total, speed in
                Task { @MainActor in
                    let pct = total > 0 ? Double(sent) / Double(total) : 0
                    let spd = ByteCountFormatter.string(fromByteCount: Int64(speed), countStyle: .file) + "/s"
                    self.updateBarJob(jobID) {
                        $0.uploadProgress = pct
                        $0.speedText = spd
                        $0.detail = "已上传 \(ByteCountFormatter.string(fromByteCount: sent, countStyle: .file)) / \(ByteCountFormatter.string(fromByteCount: total, countStyle: .file))"
                    }
                }
            }

            await triggerAndMonitorPPSInstall(
                jobID: jobID,
                remoteBar: remoteBar,
                ppsJob: ppsJob,
                config: config,
                removeRemoteBarOnSuccess: autoCleanup
            )
        } catch {
            updateBarJob(jobID) {
                $0.stage = .failed
                $0.detail = error.localizedDescription
            }
            showToast("安装失败：\(error.localizedDescription)", isError: true)
        }
    }

    func installRemoteBar(_ item: RemoteItem) {
        guard item.isBarFile else { return }
        appCenterTab = .installer
        selectedTab = .apps
        let job = BarInstallRecord(fileName: item.name, localURL: URL(fileURLWithPath: item.fullPath))
        barJobs.insert(job, at: 0)
        let jobID = job.id
        let cfg = config

        Task {
            let shortToken = String(jobID.uuidString.prefix(8)).lowercased()
            let safeName = SSHService.sanitizeFileName(item.name)
            let ppsJob = "/pps/system/installer/upd/current/job.bd_\(shortToken).bar"

            var targetBar = item.fullPath
            var copiedTemp = false

            if !item.fullPath.hasPrefix("/var/rootdata/") {
                targetBar = "/var/rootdata/bd_\(shortToken)_\(safeName)"
                copiedTemp = true
                self.updateBarJob(jobID) {
                    $0.stage = .triggering
                    $0.uploadProgress = 1.0
                    $0.detail = "复制到 /var/rootdata/ 以便系统安装器读取..."
                }
                do {
                    let cpRes = try await SSHService.run(
                        config: cfg,
                        remoteCommand: "cp \(SSHService.shellQuote(item.fullPath)) \(SSHService.shellQuote(targetBar)) && chmod 666 \(SSHService.shellQuote(targetBar))"
                    )
                    if cpRes.exitCode != 0 {
                        throw SSHError.commandFailed(cpRes.exitCode, cpRes.stderr)
                    }
                } catch {
                    self.updateBarJob(jobID) {
                        $0.stage = .failed
                        $0.detail = error.localizedDescription
                    }
                    return
                }
            } else {
                _ = try? await SSHService.run(config: cfg, remoteCommand: "chmod 666 \(SSHService.shellQuote(targetBar))")
            }

            await self.triggerAndMonitorPPSInstall(
                jobID: jobID,
                remoteBar: targetBar,
                ppsJob: ppsJob,
                config: cfg,
                removeRemoteBarOnSuccess: copiedTemp
            )
        }
    }

    private func triggerAndMonitorPPSInstall(
        jobID: UUID,
        remoteBar: String,
        ppsJob: String,
        config: SSHConfig,
        removeRemoteBarOnSuccess: Bool
    ) async {
        updateBarJob(jobID) {
            $0.stage = .triggering
            $0.uploadProgress = 1.0
            $0.detail = "写入系统 PPS 安装队列..."
        }

        let ppsPayload = "action::install\npackage_location::\(remoteBar)\nextras::\n"
        guard let payloadData = ppsPayload.data(using: .utf8) else { return }

        do {
            let trigCmd = "umask 000; cat > \(SSHService.shellQuote(ppsJob)) && chmod 666 \(SSHService.shellQuote(ppsJob))"
            let trigRes = try await SSHService.run(config: config, remoteCommand: trigCmd, stdinData: payloadData)
            if trigRes.exitCode != 0 {
                throw SSHError.commandFailed(trigRes.exitCode, trigRes.stderr)
            }

            updateBarJob(jobID) {
                $0.stage = .installing
                $0.detail = "已提交安装任务，等待设备解压与注册应用..."
            }

            // Poll PPS job status up to ~120 seconds
            var finalOutput = ""
            var succeeded = false
            var failed = false

            for attempt in 1...80 {
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                let poll = try await SSHService.run(config: config, remoteCommand: "cat \(SSHService.shellQuote(ppsJob)) 2>/dev/null || true")
                let text = poll.stdout
                finalOutput = text

                if text.contains("result::success") {
                    succeeded = true
                    break
                } else if text.contains("result::failure") || text.contains("result::error") {
                    failed = true
                    break
                } else {
                    let progressLine = text.components(separatedBy: .newlines).first(where: { $0.contains("progress::") || $0.contains("status::") })
                    updateBarJob(jobID) {
                        $0.detail = progressLine ?? "系统正在安装中... (\(attempt * 3 / 2)s)"
                    }
                }
            }

            if succeeded {
                if removeRemoteBarOnSuccess {
                    updateBarJob(jobID) {
                        $0.stage = .cleaning
                        $0.detail = "安装成功，正在清理临时包..."
                    }
                    _ = try? await SSHService.run(
                        config: config,
                        remoteCommand: "rm -f \(SSHService.shellQuote(remoteBar)) \(SSHService.shellQuote(ppsJob))"
                    )
                } else {
                    _ = try? await SSHService.run(config: config, remoteCommand: "rm -f \(SSHService.shellQuote(ppsJob))")
                }
                updateBarJob(jobID) {
                    $0.stage = .succeeded
                    $0.detail = removeRemoteBarOnSuccess ? "安装成功，已自动清理手机临时安装包！" : "安装成功！安装包保留在 \(remoteBar)"
                }
                showToast("应用安装成功，请查看手机桌面！")
            } else if failed {
                let errLine = finalOutput.components(separatedBy: .newlines).first(where: { $0.hasPrefix("result::") }) ?? finalOutput
                _ = try? await SSHService.run(config: config, remoteCommand: "rm -f \(SSHService.shellQuote(ppsJob))")
                updateBarJob(jobID) {
                    $0.stage = .failed
                    $0.detail = errLine.trimmingCharacters(in: .whitespacesAndNewlines)
                }
                showToast("安装失败：\(errLine)", isError: true)
            } else {
                updateBarJob(jobID) {
                    $0.stage = .failed
                    $0.detail = "等待安装状态超时，请查看手机桌面是否已出现图标。最后状态：\(finalOutput)"
                }
            }
        } catch {
            updateBarJob(jobID) {
                $0.stage = .failed
                $0.detail = error.localizedDescription
            }
            showToast("安装过程出错：\(error.localizedDescription)", isError: true)
        }
    }

    func installAddonZip(_ localURL: URL) {
        guard localURL.pathExtension.lowercased() == "zip" else {
            showToast("请选择 .zip 格式的 AutoRoot 系统插件包（例如 volte.zip）", isError: true)
            return
        }
        isInstallingAddon = true
        addonInstallLog = "正在上传 \(localURL.lastPathComponent) 到手机...\n"
        let cfg = config
        let safeName = SSHService.sanitizeFileName(localURL.lastPathComponent)
        let remoteZip = "/var/rootdata/addon_\(safeName)"
        let flag = CancelFlag()

        Task {
            do {
                try await SSHService.uploadFile(
                    config: cfg,
                    localURL: localURL,
                    remotePath: remoteZip,
                    chmod: "666",
                    cancelFlag: flag
                ) { sent, total, _ in
                    Task { @MainActor in
                        let pct = total > 0 ? Int(Double(sent) / Double(total) * 100) : 0
                        self.addonInstallLog = "正在上传 \(localURL.lastPathComponent)... \(pct)%\n"
                    }
                }
                self.addonInstallLog += "上传完成，正在调用 /var/rootdata/installer 执行安装...\n"
                let res = try await SSHService.run(
                    config: cfg,
                    remoteCommand: "/var/rootdata/installer \(SSHService.shellQuote(remoteZip)) ; rm -f \(SSHService.shellQuote(remoteZip))"
                )
                self.addonInstallLog += res.stdout + (res.stderr.isEmpty ? "" : "\n[stderr]\n\(res.stderr)")
                if res.exitCode == 0 {
                    self.showToast("系统插件安装执行完毕，请按日志提示决定是否重启")
                } else {
                    self.showToast("插件安装返回非零状态 (\(res.exitCode))", isError: true)
                }
            } catch {
                self.addonInstallLog += "\n错误：\(error.localizedDescription)"
                self.showToast(error.localizedDescription, isError: true)
            }
            self.isInstallingAddon = false
        }
    }

    // MARK: - Device & Root Settings

    func loadDeviceInfo() async {
        isLoadingDevice = true
        do {
            let cmd = """
            echo '===DF==='
            df -h 2>/dev/null || df -k
            echo '===FLAGS==='
            ls -1 /var/rootdata 2>/dev/null || true
            echo '===NVRAM==='
            ls -1 /accounts/1000/shared/downloads/nvram 2>/dev/null || true
            echo '===SSHD==='
            grep -i 'UseDNS' /var/etc/ssh/sshd_config 2>/dev/null || true
            echo '===BERRYCORE==='
            if [ -f /accounts/1000/shared/misc/berrycore/env.sh ]; then
              echo INSTALLED
              cat /accounts/1000/shared/misc/berrycore/VERSION 2>/dev/null || true
            fi
            echo '===STOP==='
            cat /var/rootdata/stop.services 2>/dev/null || true
            """
            let res = try await SSHService.run(config: config, remoteCommand: cmd)
            if res.exitCode == 0 {
                let text = res.stdout
                let dfSection = extractSection(text, start: "===DF===", end: "===FLAGS===")
                let flagsSection = extractSection(text, start: "===FLAGS===", end: "===NVRAM===")
                let nvramSection = extractSection(text, start: "===NVRAM===", end: "===SSHD===")
                let sshdSection = extractSection(text, start: "===SSHD===", end: "===BERRYCORE===")
                let bcSection = extractSection(text, start: "===BERRYCORE===", end: "===STOP===")
                let stopSection = extractSection(text, start: "===STOP===", end: nil)

                diskUsages = SSHService.parseDfOutput(dfSection)
                isSshFastEnabled = sshdSection.lowercased().contains("usedns") && sshdSection.lowercased().contains("no")
                let bcLines = bcSection.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                isBerryCoreInstalled = bcLines.first == "INSTALLED"
                berryCoreVersion = bcLines.count > 1 ? bcLines[1] : ""

                let flagSet = Set(flagsSection.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) })
                rootFlags = RootFlags(
                    useRoot: flagSet.contains("use.root"),
                    useSshd: flagSet.contains("use.sshd"),
                    useBerryCore: flagSet.contains("use.berrycore"),
                    backupNvram: flagSet.contains("backup.nvram"),
                    runSilent: flagSet.contains("run.silent"),
                    trustLock: flagSet.contains("trust.lock")
                )

                nvramFiles = nvramSection.components(separatedBy: .newlines)
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }

                stopServicesText = stopSection.trimmingCharacters(in: .newlines)
            }
        } catch {
            showToast("读取设备信息失败：\(error.localizedDescription)", isError: true)
        }
        isLoadingDevice = false
    }

    private func extractSection(_ text: String, start: String, end: String?) -> String {
        guard let sRange = text.range(of: start) else { return "" }
        let afterStart = text[sRange.upperBound...]
        if let end = end, let eRange = afterStart.range(of: end) {
            return String(afterStart[..<eRange.lowerBound])
        }
        return String(afterStart)
    }

    func setRootFlag(fileName: String, enabled: Bool) async {
        let path = "/var/rootdata/\(fileName)"
        let cmd = enabled ? "touch \(SSHService.shellQuote(path))" : "rm -f \(SSHService.shellQuote(path))"
        do {
            let res = try await SSHService.run(config: config, remoteCommand: cmd)
            if res.exitCode != 0 {
                throw SSHError.commandFailed(res.exitCode, res.stderr)
            }
            showToast("已\(enabled ? "开启" : "关闭") \(fileName)（重启手机后生效）")
            await loadDeviceInfo()
        } catch {
            showToast("修改开关失败：\(error.localizedDescription)", isError: true)
            await loadDeviceInfo()
        }
    }

    func saveStopServices() async {
        let normalized = stopServicesText.replacingOccurrences(of: "\r\n", with: "\n") + "\n"
        guard let data = normalized.data(using: .utf8) else { return }
        isSavingStopServices = true
        defer { isSavingStopServices = false }
        do {
            let res = try await SSHService.run(
                config: config,
                remoteCommand: "cat > /var/rootdata/stop.services && chmod 644 /var/rootdata/stop.services",
                stdinData: data
            )
            if res.exitCode != 0 {
                throw SSHError.commandFailed(res.exitCode, res.stderr)
            }
            showToast("已保存 stop.services（重启手机后生效）")
        } catch {
            showToast("保存失败：\(error.localizedDescription)", isError: true)
        }
    }

    func backupNvramToMac(destinationFolder: URL) async {
        isBackingUpNvram = true
        defer { isBackingUpNvram = false }
        if nvramFiles.isEmpty {
            await loadDeviceInfo()
        }
        guard !nvramFiles.isEmpty else {
            showToast("手机 /accounts/1000/shared/downloads/nvram 中暂未找到备份文件", isError: true)
            return
        }

        let df = DateFormatter()
        df.dateFormat = "yyyyMMdd-HHmmss"
        let subfolder = destinationFolder.appendingPathComponent("BB10-NVRAM-\(df.string(from: Date()))")
        do {
            try FileManager.default.createDirectory(at: subfolder, withIntermediateDirectories: true)
        } catch {
            showToast("无法创建本地备份目录：\(error.localizedDescription)", isError: true)
            return
        }

        var count = 0
        for file in nvramFiles {
            let remote = "/accounts/1000/shared/downloads/nvram/\(file)"
            let local = subfolder.appendingPathComponent(file)
            do {
                try await SSHService.downloadFile(
                    config: config,
                    remotePath: remote,
                    localURL: local,
                    expectedSize: 0,
                    cancelFlag: CancelFlag()
                ) { _, _, _ in }
                count += 1
            } catch {
                showToast("拉取 \(file) 失败：\(error.localizedDescription)", isError: true)
            }
        }
        if count > 0 {
            showToast("已成功备份 \(count) 个 NVRAM 文件到 \(subfolder.lastPathComponent)")
            NSWorkspace.shared.activateFileViewerSelecting([subfolder])
        }
    }

    func optimizeSshdUseDnsNo() async {
        isOptimizingSsh = true
        defer { isOptimizingSsh = false }
        let cmd = """
        if grep -qi '^[[:space:]]*UseDNS' /var/etc/ssh/sshd_config 2>/dev/null; then
          echo ALREADY_SET
        else
          cp /var/etc/ssh/sshd_config /tmp/sshd_config.new &&
          echo '' >> /tmp/sshd_config.new &&
          echo 'UseDNS no' >> /tmp/sshd_config.new &&
          /usr/sbin/sshd -t -f /tmp/sshd_config.new &&
          cp /tmp/sshd_config.new /var/etc/ssh/sshd_config &&
          rm -f /tmp/sshd_config.new &&
          echo ADDED
        fi
        """
        do {
            let res = try await SSHService.run(config: config, remoteCommand: cmd)
            if res.exitCode != 0 {
                throw SSHError.commandFailed(res.exitCode, res.stderr.isEmpty ? res.stdout : res.stderr)
            }
            if res.stdout.contains("ADDED") {
                // Reload sshd cleanly via SIGHUP (re-reads sshd_config without killing active session or holding pipes)
                _ = try? await SSHService.run(config: config, remoteCommand: "slay -s HUP sshd >/dev/null 2>&1 || true")
                isSshFastEnabled = true
                showToast("已通过配置校验并启用 UseDNS no，现在每次操作都将变成秒连！")
            } else {
                isSshFastEnabled = true
                showToast("已经开启过 SSH 加速（UseDNS no 已生效），无需重复设置！")
            }
        } catch {
            showToast("优化 sshd 失败：\(error.localizedDescription)", isError: true)
        }
    }

    func rebootPhone() async {
        let cmd = """
        export PATH="/base/bin:/base/sbin:/bin:/sbin:/usr/bin:/usr/sbin:$PATH"
        export LD_LIBRARY_PATH="/lib:/usr/lib:/lib/dll:/base/lib:/base/usr/lib:/base/lib/dll:${LD_LIBRARY_PATH:-}"
        SHUT=""
        for p in /bin/shutdown /base/bin/shutdown /sbin/shutdown /base/sbin/shutdown /usr/sbin/shutdown; do
          if [ -x "$p" ]; then SHUT="$p"; break; fi
        done
        if [ -n "$SHUT" ]; then
          on -d sh -c "sleep 1; '$SHUT' -f -S reboot </dev/null >/tmp/bd_reboot.log 2>&1" </dev/null >/dev/null 2>&1
          echo REBOOT_TRIGGERED
        else
          echo "未找到 QNX shutdown 命令" >&2
          exit 1
        fi
        """
        do {
            let res = try await SSHService.run(config: config, remoteCommand: cmd, useMultiplex: false)
            if res.exitCode != 0 && !res.stdout.contains("REBOOT_TRIGGERED") {
                let err = res.stderr.isEmpty ? res.stdout : res.stderr
                throw SSHError.commandFailed(res.exitCode, err)
            }
            SSHService.closeAllControlMasters()
            terminalSession.stop()
            isConnected = false
            connectionStatusText = "设备重启中..."
            showToast("已通过 QNX shutdown -f -S reboot 发送重启指令，设备即将重启")
        } catch {
            showToast("发送重启指令失败：\(error.localizedDescription)", isError: true)
        }
    }

    func cancelBerryCoreInstall() {
        berryCoreCancelFlag?.cancel()
    }

    func installBerryCoreOneClick() {
        let folder = URL(fileURLWithPath: (berryCoreFolderPath as NSString).expandingTildeInPath)
        let zipURL = folder.appendingPathComponent("berrycore.zip")
        let shURL = folder.appendingPathComponent("install.sh")

        guard FileManager.default.fileExists(atPath: zipURL.path),
              FileManager.default.fileExists(atPath: shURL.path) else {
            showToast("目录中缺少 berrycore.zip 或 install.sh，请先选择正确的 BerryCore 文件夹", isError: true)
            return
        }

        isInstallingBerryCore = true
        berryCoreUploadProgress = 0
        berryCoreSpeedText = ""
        berryCoreStage = "准备中..."
        berryCoreLog = "=== 开始全自动安装 BerryCore ===\n"
        let flag = CancelFlag()
        berryCoreCancelFlag = flag
        let cfg = config
        let autoClean = autoCleanupBerryCoreZip

        Task {
            defer {
                self.isInstallingBerryCore = false
                self.berryCoreCancelFlag = nil
            }
            do {
                let localSize = (try? FileManager.default.attributesOfItem(atPath: zipURL.path)[.size] as? NSNumber)?.int64Value ?? 0

                // 1. Ensure /accounts/1000/shared/documents exists and check if berrycore.zip already uploaded
                self.berryCoreStage = "1/4 检查手机环境并上传 install.sh..."
                let prep = try await SSHService.run(
                    config: cfg,
                    remoteCommand: "mkdir -p /accounts/1000/shared/documents /accounts/1000/shared/misc; ls -l /accounts/1000/shared/documents/berrycore.zip 2>/dev/null || true"
                )
                let remoteAlreadyMatches = localSize > 0 && prep.stdout.contains(" \(localSize) ")

                try await SSHService.uploadFile(
                    config: cfg,
                    localURL: shURL,
                    remotePath: "/accounts/1000/shared/documents/install.sh",
                    chmod: "755",
                    cancelFlag: flag
                ) { _, _, _ in }
                self.berryCoreLog += "✓ 已上传 install.sh\n"

                // 2. Upload berrycore.zip (300 MB) if not already on device with exact size
                if remoteAlreadyMatches {
                    self.berryCoreUploadProgress = 1.0
                    self.berryCoreLog += "✓ 手机 documents 目录已存在完整 berrycore.zip (\(localSize) 字节)，跳过重复上传\n"
                } else {
                    self.berryCoreStage = "2/4 正在上传 berrycore.zip (约 300 MB，请保持手机亮屏)..."
                    self.berryCoreLog += "正在上传 berrycore.zip 到 /accounts/1000/shared/documents/ ...\n"
                    try await SSHService.uploadFile(
                        config: cfg,
                        localURL: zipURL,
                        remotePath: "/accounts/1000/shared/documents/berrycore.zip",
                        chmod: "666",
                        cancelFlag: flag
                    ) { sent, total, speed in
                        Task { @MainActor in
                            self.berryCoreUploadProgress = total > 0 ? Double(sent) / Double(total) : 0
                            self.berryCoreSpeedText = ByteCountFormatter.string(fromByteCount: Int64(speed), countStyle: .file) + "/s"
                        }
                    }
                    self.berryCoreLog += "✓ berrycore.zip 上传完成！\n"
                }

                // 3. Ensure use.berrycore flag is set
                let needRebootHint = !self.rootFlags.useBerryCore
                if needRebootHint {
                    _ = try? await SSHService.run(config: cfg, remoteCommand: "touch /var/rootdata/use.berrycore")
                    self.berryCoreLog += "✓ 已自动开启 /var/rootdata/use.berrycore（装完后重启一次手机生效 PathTrust）\n"
                }

                // 4. Run install.sh -y remotely with HOME pointing to Term49 data dir
                self.berryCoreStage = "3/4 正在手机上解压安装 70+ 软件包（约 8~15 分钟，请耐心等待）..."
                self.berryCoreLog += "开始在手机端执行 install.sh -y（实时输出）：\n----------------------------------------\n"

                let remoteInstallCmd = """
                export PATH="/base/bin:/base/usr/bin:/bin:/usr/bin:/sbin:/usr/sbin:$PATH"
                T49_APP=""
                for d in /accounts/1000/appdata/com.example.Term49*; do
                  if [ -d "$d/data" ]; then T49_APP="$d"; break; fi
                done
                if [ -n "$T49_APP" ] && [ -d "$T49_APP/data" ]; then
                  export HOME="$T49_APP/data"
                  echo "[BerryDock] 检测到 Term49 目录: $HOME"
                else
                  export HOME="/accounts/1000/shared/misc"
                  echo "[BerryDock] 未找到 Term49 data，使用 $HOME"
                fi
                cd /accounts/1000/shared/documents && sh install.sh -y
                RC=$?
                chmod 666 "$HOME/.profile" "$HOME/.term48rc" 2>/dev/null || true
                chmod -R a+rX /accounts/1000/shared/misc/berrycore 2>/dev/null || true
                exit $RC
                """

                let rc = try await SSHService.runStreaming(
                    config: cfg,
                    remoteCommand: remoteInstallCmd,
                    cancelFlag: flag
                ) { chunk in
                    Task { @MainActor in
                        self.berryCoreLog += chunk
                        // Keep log bounded to avoid UI slowdown on huge unzip output
                        if self.berryCoreLog.count > 40000 {
                            self.berryCoreLog = String(self.berryCoreLog.suffix(30000))
                        }
                    }
                }

                if rc != 0 {
                    throw SSHError.commandFailed(rc, "install.sh 返回退出码 \(rc)，请查看上方日志")
                }

                // 5. Optional cleanup of the two 300 MB zip copies (saves ~600 MB on phone)
                if autoClean {
                    self.berryCoreStage = "4/4 正在清理手机上 600 MB 临时压缩包..."
                    _ = try? await SSHService.run(
                        config: cfg,
                        remoteCommand: "rm -f /accounts/1000/shared/documents/berrycore.zip /accounts/1000/shared/misc/berrycore/berrycore.zip /accounts/1000/shared/documents/install.sh"
                    )
                    self.berryCoreLog += "\n✓ 已自动清理手机上的临时 berrycore.zip（释放约 600 MB 空间）\n"
                }

                self.berryCoreStage = "安装完成！"
                self.berryCoreLog += "\n=== 🎉 BerryCore 安装全部完成！ ===\n"
                await self.loadDeviceInfo()
                if needRebootHint {
                    self.showToast("BerryCore 安装成功！请点「设备与 Root → 重启手机」让 use.berrycore 生效。")
                } else {
                    self.showToast("BerryCore 安装成功！现在可以在「快捷终端」和手机 Term49 中使用全部工具。")
                }
            } catch {
                self.berryCoreStage = "安装中断/失败"
                self.berryCoreLog += "\n[错误] \(error.localizedDescription)\n"
                self.showToast("BerryCore 安装失败：\(error.localizedDescription)", isError: true)
            }
        }
    }

    // MARK: - Console

    func runConsoleCommand(_ rawCommand: String) async {
        let cmd = rawCommand.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cmd.isEmpty else { return }
        isRunningCommand = true
        let execCmd: String
        if useBerryCoreEnvInConsole && isBerryCoreInstalled {
            execCmd = ". /accounts/1000/shared/misc/berrycore/env.sh >/dev/null 2>&1; \(cmd)"
        } else {
            execCmd = cmd
        }
        do {
            let res = try await SSHService.run(config: config, remoteCommand: execCmd)
            var combined = res.stdout
            if !res.stderr.isEmpty {
                if !combined.isEmpty && !combined.hasSuffix("\n") { combined += "\n" }
                combined += res.stderr
            }
            if combined.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                combined = "(命令已执行，无输出)"
            }
            consoleEntries.append(ConsoleEntry(timestamp: Date(), command: cmd, output: combined, exitCode: res.exitCode))
        } catch {
            consoleEntries.append(ConsoleEntry(timestamp: Date(), command: cmd, output: error.localizedDescription, exitCode: -1))
        }
        isRunningCommand = false
    }

    // MARK: - Module A: Interactive PTY Terminal & Native Terminal Launcher

    func startInteractiveTerminal() {
        guard isConnected else {
            showToast(tr("请先连接到 BlackBerry 10 设备", "Please connect to a BlackBerry 10 device first"), isError: true)
            return
        }
        terminalSession.start(
            config: config,
            loadBerryCore: useBerryCoreEnvInConsole && isBerryCoreInstalled,
            isEnglish: isEnglish
        )
    }

    func sendInteractiveCommand() {
        let cmd = terminalInput
        let trimmed = cmd.trimmingCharacters(in: .whitespacesAndNewlines)
        terminalInput = ""
        if !trimmed.isEmpty {
            if terminalHistory.last != trimmed {
                terminalHistory.append(trimmed)
                if terminalHistory.count > 200 { terminalHistory.removeFirst() }
            }
            terminalHistoryIndex = -1
        }
        if !terminalSession.isActive {
            startInteractiveTerminal()
            let captured = cmd
            Task {
                try? await Task.sleep(nanoseconds: 900_000_000)
                self.terminalSession.sendCommand(captured)
            }
        } else {
            terminalSession.sendCommand(cmd)
        }
    }

    func recallPreviousTerminalHistory() {
        guard !terminalHistory.isEmpty else { return }
        if terminalHistoryIndex < 0 {
            terminalHistoryIndex = terminalHistory.count - 1
        } else if terminalHistoryIndex > 0 {
            terminalHistoryIndex -= 1
        }
        terminalInput = terminalHistory[terminalHistoryIndex]
    }

    func recallNextTerminalHistory() {
        guard !terminalHistory.isEmpty, terminalHistoryIndex >= 0 else { return }
        if terminalHistoryIndex < terminalHistory.count - 1 {
            terminalHistoryIndex += 1
            terminalInput = terminalHistory[terminalHistoryIndex]
        } else {
            terminalHistoryIndex = -1
            terminalInput = ""
        }
    }

    func openNativeMacTerminal() {
        do {
            try InteractiveTerminalSession.openInMacTerminal(
                config: config,
                loadBerryCore: useBerryCoreEnvInConsole && isBerryCoreInstalled
            )
            showToast(tr("已在 macOS 原生终端中打开完整 SSH 会话", "Opened full SSH session in macOS Terminal"))
        } catch {
            showToast(tr("打开 macOS 终端失败：", "Failed to open macOS Terminal: ") + error.localizedDescription, isError: true)
        }
    }

    // MARK: - Module C: Remote Text Editor, Mac Quick Preview & Remote Unzip

    func openRemoteTextEditor(for item: RemoteItem) async {
        guard !item.isDirectory else { return }
        isLoadingEditor = true
        editingRemotePath = item.fullPath
        editingFileName = item.name
        do {
            let text = try await SSHService.readRemoteTextFile(config: config, remotePath: item.fullPath)
            editingContent = text
            editingOriginalContent = text
            showFileEditorSheet = true
        } catch {
            showToast(tr("打开文件失败：", "Failed to open file: ") + error.localizedDescription, isError: true)
        }
        isLoadingEditor = false
    }

    func saveRemoteTextEditor() async {
        guard !editingRemotePath.isEmpty else { return }
        isSavingEditor = true
        defer { isSavingEditor = false }
        do {
            try await SSHService.writeRemoteTextFile(config: config, remotePath: editingRemotePath, content: editingContent)
            editingOriginalContent = editingContent
            showToast(tr("已保存 \(editingFileName) 到手机", "Saved \(editingFileName) to device"))
            await loadDirectory(currentPath)
        } catch {
            showToast(tr("保存失败：", "Save failed: ") + error.localizedDescription, isError: true)
        }
    }

    func previewFileOnMac(_ item: RemoteItem) {
        guard !item.isDirectory else { return }
        isPreviewingFile = true
        let previewDir = URL(fileURLWithPath: "/tmp/berrydock_preview_\(ProcessInfo.processInfo.processIdentifier)")
        try? FileManager.default.createDirectory(at: previewDir, withIntermediateDirectories: true)
        let localURL = previewDir.appendingPathComponent(item.name)
        let cfg = config
        showToast(tr("正在拉取 \(item.name) 到 Mac 预览...", "Fetching \(item.name) to Mac for preview..."))
        Task {
            defer { self.isPreviewingFile = false }
            do {
                try await SSHService.downloadFile(
                    config: cfg,
                    remotePath: item.fullPath,
                    localURL: localURL,
                    expectedSize: item.size,
                    cancelFlag: CancelFlag()
                ) { _, _, _ in }
                NSWorkspace.shared.open(localURL)
            } catch {
                self.showToast(self.tr("拉取预览失败：", "Preview failed: ") + error.localizedDescription, isError: true)
            }
        }
    }

    func extractRemoteZip(_ item: RemoteItem) async {
        guard item.isZipFile else { return }
        let baseName = (item.name as NSString).deletingPathExtension
        let destDir = SSHService.joinPath(currentPath, baseName.isEmpty ? "extracted" : baseName)
        showToast(tr("正在手机上解压 \(item.name)...", "Extracting \(item.name) on device..."))
        do {
            _ = try await SSHService.extractRemoteZip(config: config, zipPath: item.fullPath, destinationDir: destDir)
            showToast(tr("已解压到 \(destDir)", "Extracted to \(destDir)"))
            await loadDirectory(currentPath)
        } catch {
            showToast(tr("解压失败：", "Extraction failed: ") + error.localizedDescription, isError: true)
        }
    }

    // MARK: - Module B: Installed Apps & Process Control

    func loadAppsAndProcesses() async {
        guard isConnected else { return }
        isLoadingApps = true
        defer { isLoadingApps = false }
        do {
            let result = try await SSHService.listInstalledAppsAndProcesses(config: config)
            installedApps = result.apps
            runningProcesses = result.processes
        } catch {
            showToast(tr("读取应用与进程列表失败：", "Failed to load apps & processes: ") + error.localizedDescription, isError: true)
        }
    }

    func launchApp(_ app: InstalledApp) async {
        do {
            try await SSHService.launchApp(config: config, appFullDir: app.id)
            showToast(tr("已向设备发送启动指令：\(app.displayName)", "Launch command sent for \(app.displayName)"))
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            await loadAppsAndProcesses()
        } catch {
            showToast(tr("启动应用失败：", "Launch failed: ") + error.localizedDescription, isError: true)
        }
    }

    func stopApp(_ app: InstalledApp) async {
        guard !app.runningPIDs.isEmpty else { return }
        do {
            try await SSHService.killPIDs(config: config, pids: app.runningPIDs, force: true)
            showToast(tr("已强制停止 \(app.displayName)", "Force stopped \(app.displayName)"))
            try? await Task.sleep(nanoseconds: 600_000_000)
            await loadAppsAndProcesses()
        } catch {
            showToast(tr("停止应用失败：", "Stop failed: ") + error.localizedDescription, isError: true)
        }
    }

    func uninstallApp(_ app: InstalledApp) async {
        guard !app.isProtectedRootCore else {
            showToast(tr("该应用为系统/Root 核心组件，已锁定禁止卸载", "Protected core/root component — uninstall disabled"), isError: true)
            return
        }
        uninstallingPackageId = app.packageId
        defer { uninstallingPackageId = nil }
        showToast(tr("正在卸载 \(app.displayName)...", "Uninstalling \(app.displayName)..."))
        do {
            try await SSHService.uninstallApp(config: config, packageId: app.packageId)
            showToast(tr("已成功卸载 \(app.displayName)", "Uninstalled \(app.displayName)"))
            await loadAppsAndProcesses()
        } catch {
            showToast(tr("卸载失败：", "Uninstall failed: ") + error.localizedDescription, isError: true)
        }
    }

    func openAppDataDir(_ app: InstalledApp) {
        selectedTab = .files
        Task {
            await loadDirectory(app.hasDataDir ? app.dataDir : app.appDir)
        }
    }

    func killProcess(_ proc: RunningProcess, force: Bool = false) async {
        guard !proc.isProtectedSystem else {
            showToast(tr("受保护的系统核心进程 (\(proc.name))，禁止直接结束", "Protected system process (\(proc.name))"), isError: true)
            return
        }
        do {
            try await SSHService.killPIDs(config: config, pids: [proc.pid], force: force)
            showToast(tr("已发送结束信号给 \(proc.name) (PID \(proc.pid))", "Signal sent to \(proc.name) (PID \(proc.pid))"))
            try? await Task.sleep(nanoseconds: 500_000_000)
            await loadAppsAndProcesses()
        } catch {
            showToast(tr("结束进程失败：", "Failed to terminate process: ") + error.localizedDescription, isError: true)
        }
    }

    // MARK: - Module D: BerryCore qpkg Graphical Store

    func loadQpkgCatalog(forceRefresh: Bool = false) async {
        guard isConnected else { return }
        isLoadingQpkg = true
        defer { isLoadingQpkg = false }

        // 1. Read installed qpkg log, local cache, and bundled CATALOG from phone in one fast SSH call
        let remoteCmd = """
        BC="/accounts/1000/shared/misc/berrycore"
        echo '===INSTALLED==='
        cat "$BC/.qpkg/installed" 2>/dev/null || true
        echo '===CATALOG==='
        cat "$BC/CATALOG" 2>/dev/null || true
        echo '===CACHED_PKGS==='
        cat "$BC/.cache/qpkg/PACKAGES" 2>/dev/null || true
        echo '===CACHED_FEAT==='
        cat "$BC/.cache/qpkg/FEATURED" 2>/dev/null || true
        """
        var installedText = ""
        var catalogText = ""
        var packagesText = ""
        var featuredText = ""

        do {
            let res = try await SSHService.run(config: config, remoteCommand: remoteCmd)
            installedText = SSHService.extractBetween(res.stdout, start: "===INSTALLED===", end: "===CATALOG===")
            catalogText = SSHService.extractBetween(res.stdout, start: "===CATALOG===", end: "===CACHED_PKGS===")
            packagesText = SSHService.extractBetween(res.stdout, start: "===CACHED_PKGS===", end: "===CACHED_FEAT===")
            featuredText = SSHService.extractBetween(res.stdout, start: "===CACHED_FEAT===", end: nil)
        } catch {
            showToast("读取手机 BerryCore 信息失败：\(error.localizedDescription)", isError: true)
        }

        // 2. Fetch live PACKAGES & FEATURED from sw7ft/BerryCore via fast macOS URLSession when forced or empty
        if forceRefresh || packagesText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            async let livePkgs = fetchURLText("https://raw.githubusercontent.com/sw7ft/BerryCore/main/ports/PACKAGES")
            async let liveFeat = fetchURLText("https://raw.githubusercontent.com/sw7ft/BerryCore/main/ports/FEATURED")
            let (p, f) = await (livePkgs, liveFeat)
            if let p, !p.isEmpty { packagesText = p }
            if let f, !f.isEmpty { featuredText = f }
        }

        qpkgPackages = SSHService.parseQpkgCatalog(
            packagesText: packagesText,
            featuredText: featuredText,
            installedText: installedText
        )
        qpkgBundledTools = SSHService.parseBundledCatalog(catalogText)
    }

    private func fetchURLText(_ urlString: String) async -> String? {
        guard let url = URL(string: urlString) else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 10)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    func cancelQpkgAction() {
        qpkgCancelFlag?.cancel()
    }

    func installQpkgPackage(_ pkgName: String) {
        runQpkgStreaming(
            title: tr("正在安装 \(pkgName)...", "Installing \(pkgName)..."),
            command: "QPKG_YES=1 BERRYCORE_QUIET=1 . /accounts/1000/shared/misc/berrycore/env.sh >/dev/null 2>&1; QPKG_YES=1 qpkg install \(SSHService.shellQuote(pkgName))",
            successMessage: tr("qpkg 软件包 \(pkgName) 安装完成！", "Installed \(pkgName) via qpkg!")
        )
    }

    func removeQpkgPackage(_ pkgName: String) {
        runQpkgStreaming(
            title: tr("正在卸载 \(pkgName)...", "Removing \(pkgName)..."),
            command: "QPKG_YES=1 BERRYCORE_QUIET=1 . /accounts/1000/shared/misc/berrycore/env.sh >/dev/null 2>&1; QPKG_YES=1 qpkg remove -y \(SSHService.shellQuote(pkgName))",
            successMessage: tr("已卸载 \(pkgName)", "Removed \(pkgName)")
        )
    }

    func updateBerryCoreViaQpkg() {
        runQpkgStreaming(
            title: tr("正在检查并更新 BerryCore...", "Checking & updating BerryCore..."),
            command: "QPKG_YES=1 BERRYCORE_QUIET=1 . /accounts/1000/shared/misc/berrycore/env.sh >/dev/null 2>&1; yes | qpkg update",
            successMessage: tr("BerryCore 更新流程已完成！", "BerryCore update finished!")
        )
    }

    private func runQpkgStreaming(title: String, command: String, successMessage: String) {
        guard isConnected, isBerryCoreInstalled else {
            showToast(tr("请先连接设备并确认已安装 BerryCore", "Connect to a device with BerryCore installed first"), isError: true)
            return
        }
        isRunningQpkgAction = true
        qpkgActionTitle = title
        qpkgActionLog = "=== \(title) ===\n"
        showQpkgLogPanel = true
        let flag = CancelFlag()
        qpkgCancelFlag = flag
        let cfg = config

        Task {
            defer {
                self.isRunningQpkgAction = false
                self.qpkgCancelFlag = nil
            }
            do {
                let rc = try await SSHService.runStreaming(
                    config: cfg,
                    remoteCommand: command,
                    cancelFlag: flag
                ) { chunk in
                    Task { @MainActor in
                        self.qpkgActionLog += InteractiveTerminalSession.sanitizeTerminalChunk(chunk)
                        if self.qpkgActionLog.count > 40000 {
                            self.qpkgActionLog = String(self.qpkgActionLog.suffix(30000))
                        }
                    }
                }
                if rc == 0 {
                    self.qpkgActionTitle = self.tr("执行完成", "Completed")
                    self.qpkgActionLog += "\n✓ OK (exit 0)\n"
                    self.showToast(successMessage)
                    await self.loadQpkgCatalog(forceRefresh: false)
                    await self.loadDeviceInfo()
                } else {
                    self.qpkgActionTitle = self.tr("执行失败 (exit \(rc))", "Failed (exit \(rc))")
                    self.qpkgActionLog += "\n✗ Exit code \(rc)\n"
                    self.showToast(self.tr("qpkg 执行返回错误 (\(rc))，请查看下方日志", "qpkg exited with \(rc); check log below"), isError: true)
                }
            } catch {
                self.qpkgActionTitle = self.tr("已取消 / 失败", "Cancelled / Failed")
                self.qpkgActionLog += "\n[Error] \(error.localizedDescription)\n"
                self.showToast(error.localizedDescription, isError: true)
            }
        }
    }
}
