import SwiftUI
import AppKit

// MARK: - Module C: Remote Text Editor Sheet

struct RemoteTextEditorSheet: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 10) {
                Image(systemName: "doc.text.fill")
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(state.editingFileName)
                            .font(.headline)
                        if state.hasUnsavedEditorChanges {
                            Text(state.tr("未保存", "Unsaved"))
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.orange.opacity(0.16), in: Capsule())
                        }
                    }
                    Text(state.editingRemotePath)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                Button {
                    let fakeItem = RemoteItem(
                        id: state.editingRemotePath,
                        name: state.editingFileName,
                        fullPath: state.editingRemotePath,
                        permissions: "", owner: "", group: "", size: 0, modified: "",
                        isDirectory: false, isSymlink: false, symlinkTarget: nil
                    )
                    Task { await state.openRemoteTextEditor(for: fakeItem) }
                } label: {
                    Label(state.tr("重新加载", "Reload"), systemImage: "arrow.clockwise")
                }
                .controlSize(.small)
                .disabled(state.isLoadingEditor || state.isSavingEditor)

                Button(state.tr("关闭", "Close")) {
                    state.showFileEditorSheet = false
                }
                .keyboardShortcut(.escape, modifiers: [])
                .controlSize(.small)

                Button {
                    Task { await state.saveRemoteTextEditor() }
                } label: {
                    if state.isSavingEditor {
                        HStack(spacing: 5) {
                            ProgressView().controlSize(.mini)
                            Text(state.tr("保存中...", "Saving..."))
                        }
                    } else {
                        Label(state.tr("保存到手机", "Save to Device"), systemImage: "square.and.arrow.down.on.square")
                    }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut("s", modifiers: .command)
                .controlSize(.small)
                .disabled(state.isSavingEditor || !state.hasUnsavedEditorChanges)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.bar)

            Divider()

            TextEditor(text: $state.editingContent)
                .font(.system(size: 13, design: .monospaced))
                .scrollContentBackground(.visible)
                .padding(8)

            Divider()

            HStack {
                let lineCount = max(1, state.editingContent.components(separatedBy: .newlines).count)
                Text(state.tr(
                    "行数：\(lineCount)  ·  字符：\(state.editingContent.count)  ·  UTF-8",
                    "Lines: \(lineCount)  ·  Chars: \(state.editingContent.count)  ·  UTF-8"
                ))
                .font(.caption)
                .foregroundStyle(.secondary)
                Spacer()
                Text(state.tr("快捷键：⌘S 保存回设备 · Esc 关闭", "Shortcuts: ⌘S Save · Esc Close"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(.bar)
        }
        .frame(minWidth: 760, minHeight: 540)
    }
}

// MARK: - Module B: App Center (Installed Apps + .bar/BerryCore Installer + Processes)

struct AppCenterView: View {
    @EnvironmentObject var state: AppState

    private var en: Bool { state.isEnglish }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Picker("", selection: $state.appCenterTab) {
                    ForEach(AppCenterSubTab.allCases) { tab in
                        Text(tab.title(en: en)).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 440)

                Spacer()

                if state.appCenterTab != .installer {
                    Button {
                        Task { await state.loadAppsAndProcesses() }
                    } label: {
                        if state.isLoadingApps {
                            HStack(spacing: 5) {
                                ProgressView().controlSize(.mini)
                                Text(state.tr("读取中...", "Loading..."))
                            }
                        } else {
                            Label(state.tr("刷新列表", "Refresh"), systemImage: "arrow.clockwise")
                        }
                    }
                    .controlSize(.small)
                    .disabled(!state.isConnected || state.isLoadingApps)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.bar)

            Divider()

            switch state.appCenterTab {
            case .installed:
                installedAppsSection
            case .installer:
                BarInstallerView()
            case .processes:
                processesSection
            }
        }
        .onAppear {
            if state.isConnected && state.installedApps.isEmpty {
                Task { await state.loadAppsAndProcesses() }
            }
        }
        .alert(state.tr("确认卸载应用？", "Uninstall Application?"), isPresented: $state.showUninstallConfirm) {
            Button(state.tr("取消", "Cancel"), role: .cancel) {}
            Button(state.tr("确认卸载", "Uninstall"), role: .destructive) {
                if let app = state.pendingUninstallApp {
                    Task { await state.uninstallApp(app) }
                }
            }
        } message: {
            if let app = state.pendingUninstallApp {
                Text(state.tr(
                    "将通过 BB10 系统安装器卸载「\(app.displayName)」(\(app.packageName))。该应用的本地数据将被清除。",
                    "Uninstall \"\(app.displayName)\" (\(app.packageName)) via the BB10 system installer? Local app data will be removed."
                ))
            }
        }
    }

    private var installedAppsSection: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Picker("", selection: $state.appFilter) {
                    ForEach(AppListFilter.allCases) { f in
                        Text(f.title(en: en)).tag(f)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 460)

                Spacer()

                TextField(state.tr("搜索应用名或包名...", "Filter by name or package..."), text: $state.appSearchText)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 210)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)

            Divider()

            if !state.isConnected {
                emptyPlaceholder(
                    icon: "wifi.exclamationmark",
                    title: state.tr("请先连接 BlackBerry 10 设备", "Not Connected to a BlackBerry 10 Device"),
                    subtitle: state.tr("连接后可远程查看、启动、停止与卸载手机上的应用", "Connect to browse, launch, stop, and uninstall apps remotely")
                )
            } else if state.isLoadingApps && state.installedApps.isEmpty {
                VStack(spacing: 10) {
                    Spacer()
                    ProgressView(state.tr("正在扫描手机已安装应用...", "Scanning installed apps on device..."))
                    Spacer()
                }
            } else if state.filteredInstalledApps.isEmpty {
                emptyPlaceholder(
                    icon: "app.dashed",
                    title: state.tr("没有匹配的应用", "No Matching Apps"),
                    subtitle: state.tr("试试切换上方筛选条件或清空搜索关键词", "Try another filter or clear your search query")
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(state.filteredInstalledApps) { app in
                            installedAppRow(app)
                        }
                    }
                    .padding(12)
                }
            }

            Divider()

            HStack {
                let runningCount = state.installedApps.filter(\.isRunning).count
                Text(state.tr(
                    "共 \(state.filteredInstalledApps.count) 个显示 / 总计 \(state.installedApps.count) 个应用 · 当前运行中 \(runningCount) 个",
                    "Showing \(state.filteredInstalledApps.count) of \(state.installedApps.count) apps · \(runningCount) running"
                ))
                .font(.caption)
                .foregroundStyle(.secondary)
                Spacer()
                Label(
                    state.tr("Root 核心组件（AppWorld / SmartCard / Term49 等）已自动锁定保护", "Root core components (AppWorld, SmartCard, Term49, etc.) are locked"),
                    systemImage: "lock.shield.fill"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(.bar)
        }
    }

    private func installedAppRow(_ app: InstalledApp) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(kindColor(app).opacity(0.16))
                    .frame(width: 36, height: 36)
                Image(systemName: app.isAndroid ? "cpu" : (app.isProtectedRootCore ? "lock.shield.fill" : "app.fill"))
                    .foregroundStyle(kindColor(app))
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(app.displayName)
                        .font(.callout.weight(.semibold))
                        .lineLimit(1)
                    Text(app.kindLabel(en: en))
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(kindColor(app))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(kindColor(app).opacity(0.13), in: Capsule())
                    if app.isRunning {
                        HStack(spacing: 3) {
                            Circle().fill(Color.green).frame(width: 6, height: 6)
                            Text(state.tr("运行中", "Running"))
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.green)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Color.green.opacity(0.12), in: Capsule())
                    }
                }
                Text("\(app.packageName)  ·  v\(app.version)")
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            HStack(spacing: 6) {
                Button {
                    Task { await state.launchApp(app) }
                } label: {
                    Label(state.tr("启动", "Launch"), systemImage: "play.fill")
                }
                .controlSize(.small)
                .help(state.tr("通过 BB10 Launcher 在手机屏幕上启动此应用", "Launch app on device via BB10 Launcher"))

                if app.isRunning {
                    Button {
                        Task { await state.stopApp(app) }
                    } label: {
                        Label(state.tr("停止", "Stop"), systemImage: "stop.fill")
                    }
                    .controlSize(.small)
                    .tint(.orange)
                    .help("Force stop PIDs: \(app.runningPIDs.map(String.init).joined(separator: ", "))")
                }

                Button {
                    state.openAppDataDir(app)
                } label: {
                    Image(systemName: "folder")
                }
                .controlSize(.small)
                .help(app.hasDataDir
                    ? state.tr("打开数据目录：\(app.dataDir)", "Open app data folder: \(app.dataDir)")
                    : state.tr("打开安装目录：\(app.appDir)", "Open app bundle folder: \(app.appDir)")
                )

                if app.isProtectedRootCore {
                    Button {} label: {
                        Image(systemName: "lock.fill")
                    }
                    .controlSize(.small)
                    .disabled(true)
                    .help(state.tr("Root/系统核心组件，禁止卸载", "Protected core/root component"))
                } else {
                    Button(role: .destructive) {
                        state.pendingUninstallApp = app
                        state.showUninstallConfirm = true
                    } label: {
                        if state.uninstallingPackageId == app.packageId {
                            ProgressView().controlSize(.mini)
                        } else {
                            Image(systemName: "trash")
                        }
                    }
                    .controlSize(.small)
                    .disabled(state.uninstallingPackageId != nil)
                    .help(state.tr("通过系统安装器卸载此应用", "Uninstall app via system installer"))
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
    }

    private func kindColor(_ app: InstalledApp) -> Color {
        if app.isProtectedRootCore { return .orange }
        if app.isAndroid { return .green }
        if app.isSystem { return .secondary }
        return .accentColor
    }

    private var processesSection: some View {
        VStack(spacing: 0) {
            HStack {
                Text(state.tr(
                    "QNX 实时进程列表（共 \(state.filteredProcesses.count) 个）",
                    "Live QNX Processes (\(state.filteredProcesses.count))"
                ))
                .font(.callout.weight(.medium))
                Spacer()
                TextField(state.tr("按进程名 / PID / 命令搜索...", "Filter by name, PID, or command..."), text: $state.processSearchText)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 240)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)

            Divider()

            if !state.isConnected {
                emptyPlaceholder(
                    icon: "wifi.exclamationmark",
                    title: state.tr("请先连接设备", "Not Connected"),
                    subtitle: state.tr("连接后可查看并管理手机实时进程", "Connect to inspect and manage running device processes")
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(state.filteredProcesses) { proc in
                            HStack(spacing: 10) {
                                Text("\(proc.pid)")
                                    .font(.system(.caption, design: .monospaced).bold())
                                    .frame(width: 66, alignment: .trailing)
                                    .foregroundStyle(.secondary)
                                Text(proc.name)
                                    .font(.system(.callout, design: .monospaced).weight(.medium))
                                    .frame(width: 170, alignment: .leading)
                                    .lineLimit(1)
                                Text(proc.cmdline)
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Spacer()
                                if proc.isProtectedSystem {
                                    Text(state.tr("核心", "Core"))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 6)
                                } else {
                                    Button(state.tr("结束", "Term")) {
                                        Task { await state.killProcess(proc, force: false) }
                                    }
                                    .controlSize(.mini)
                                    Button(state.tr("强杀", "Kill"), role: .destructive) {
                                        Task { await state.killProcess(proc, force: true) }
                                    }
                                    .controlSize(.mini)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 6))
                        }
                    }
                    .padding(10)
                }
            }
        }
    }

    private func emptyPlaceholder(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 8) {
            Spacer()
            Image(systemName: icon)
                .font(.system(size: 34))
                .foregroundStyle(.secondary)
            Text(title).font(.headline)
            Text(subtitle).font(.callout).foregroundStyle(.secondary)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Module D: BerryCore qpkg Graphical Package Store

struct QpkgStoreView: View {
    @EnvironmentObject var state: AppState

    private var en: Bool { state.isEnglish }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(state.tr("BerryCore 软件包商店 (qpkg)", "BerryCore Package Store (qpkg)"))
                            .font(.headline)
                        if state.isBerryCoreInstalled {
                            Label(
                                state.berryCoreVersion.isEmpty
                                    ? state.tr("BerryCore 已就绪", "BerryCore Ready")
                                    : "BerryCore v\(state.berryCoreVersion)",
                                systemImage: "checkmark.seal.fill"
                            )
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.green)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Color.green.opacity(0.14), in: Capsule())
                        }
                    }
                    Text(state.tr(
                        "按需可视化搜索、安装或卸载 sw7ft/BerryCore 扩展工具包（如 berry-remote、工具、客户端等）",
                        "Browse, install, and remove ports from sw7ft/BerryCore (e.g. berry-remote, CLI tools, clients)"
                    ))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }

                Spacer()

                if !state.qpkgActionLog.isEmpty {
                    Button {
                        state.showQpkgLogPanel.toggle()
                    } label: {
                        Label(
                            state.showQpkgLogPanel ? state.tr("隐藏日志", "Hide Log") : state.tr("查看日志", "Show Log"),
                            systemImage: "text.alignleft"
                        )
                    }
                    .controlSize(.small)
                }

                Button {
                    state.updateBerryCoreViaQpkg()
                } label: {
                    Label(state.tr("检查更新", "Update BerryCore"), systemImage: "arrow.triangle.2.circlepath")
                }
                .controlSize(.small)
                .disabled(!state.isConnected || !state.isBerryCoreInstalled || state.isRunningQpkgAction)

                Button {
                    Task { await state.loadQpkgCatalog(forceRefresh: true) }
                } label: {
                    if state.isLoadingQpkg {
                        HStack(spacing: 5) {
                            ProgressView().controlSize(.mini)
                            Text(state.tr("刷新中...", "Refreshing..."))
                        }
                    } else {
                        Label(state.tr("刷新仓库", "Refresh Catalog"), systemImage: "arrow.clockwise")
                    }
                }
                .controlSize(.small)
                .disabled(!state.isConnected || state.isLoadingQpkg)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.bar)

            Divider()

            if !state.isBerryCoreInstalled {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "cube.box")
                        .font(.system(size: 40))
                        .foregroundStyle(.secondary)
                    Text(state.tr("尚未检测到 BerryCore 环境", "BerryCore Not Detected"))
                        .font(.headline)
                    Text(state.tr(
                        "请先在「应用中心 → 安装 (.bar / BerryCore)」完成 BerryCore 一键安装。",
                        "Install BerryCore first under Apps → Install (.bar / BerryCore)."
                    ))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    Button(state.tr("前往安装 BerryCore", "Go to BerryCore Installer")) {
                        state.appCenterTab = .installer
                        state.selectedTab = .apps
                    }
                    .buttonStyle(.borderedProminent)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                HStack(spacing: 10) {
                    Picker("", selection: $state.qpkgFilterMode) {
                        ForEach(QpkgFilterMode.allCases) { m in
                            Text(m.title(en: en)).tag(m)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(maxWidth: 380)

                    if state.qpkgFilterMode != .bundled {
                        Picker(state.tr("分类", "Category"), selection: $state.qpkgSelectedCategory) {
                            ForEach(state.qpkgCategories, id: \.self) { cat in
                                Text(cat == "__ALL__" ? state.tr("全部", "All") : cat).tag(cat)
                            }
                        }
                        .frame(width: 135)
                    }

                    Spacer()

                    TextField(state.tr("搜索包名或功能描述...", "Search packages..."), text: $state.qpkgSearchText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 210)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)

                Divider()

                if state.isLoadingQpkg && state.qpkgPackages.isEmpty {
                    VStack(spacing: 10) {
                        Spacer()
                        ProgressView(state.tr("正在拉取 BerryCore qpkg 软件仓库...", "Fetching BerryCore qpkg catalog..."))
                        Spacer()
                    }
                } else if state.qpkgFilterMode == .bundled {
                    bundledToolsList
                } else if state.filteredQpkgPackages.isEmpty {
                    VStack(spacing: 8) {
                        Spacer()
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 32))
                            .foregroundStyle(.secondary)
                        Text(state.qpkgPackages.isEmpty
                             ? state.tr("暂未获取到仓库列表，请点右上角「刷新仓库」", "Catalog not loaded yet — click Refresh Catalog")
                             : state.tr("没有找到匹配的软件包", "No matching packages found"))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(state.filteredQpkgPackages) { pkg in
                                qpkgRow(pkg)
                            }
                        }
                        .padding(12)
                    }
                }

                if state.showQpkgLogPanel {
                    Divider()
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            if state.isRunningQpkgAction {
                                ProgressView().controlSize(.mini)
                            }
                            Text(state.qpkgActionTitle.isEmpty ? state.tr("qpkg 执行日志", "qpkg Log") : state.qpkgActionTitle)
                                .font(.caption.weight(.semibold))
                            Spacer()
                            if state.isRunningQpkgAction {
                                Button(state.tr("取消", "Cancel"), role: .destructive) {
                                    state.cancelQpkgAction()
                                }
                                .controlSize(.mini)
                            }
                            Button(state.tr("关闭面板", "Close")) {
                                state.showQpkgLogPanel = false
                            }
                            .controlSize(.mini)
                        }
                        ScrollViewReader { proxy in
                            ScrollView {
                                Text(state.qpkgActionLog)
                                    .font(.system(.caption2, design: .monospaced))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .id("qpkg_log_end")
                            }
                            .frame(height: 150)
                            .padding(8)
                            .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 6))
                            .onChange(of: state.qpkgActionLog.count) { _, _ in
                                proxy.scrollTo("qpkg_log_end", anchor: .bottom)
                            }
                        }
                    }
                    .padding(10)
                    .background(.bar)
                }
            }
        }
        .onAppear {
            if state.isConnected && state.isBerryCoreInstalled && state.qpkgPackages.isEmpty {
                Task { await state.loadQpkgCatalog(forceRefresh: true) }
            }
        }
    }

    private func qpkgRow(_ pkg: QpkgPackage) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(pkg.name)
                        .font(.system(.callout, design: .monospaced).weight(.semibold))
                    Text("v\(pkg.version)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Text(pkg.category)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(.quaternary, in: Capsule())
                    if pkg.isFeatured {
                        Label(state.tr("精选", "Featured"), systemImage: "star.fill")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.orange.opacity(0.14), in: Capsule())
                    }
                    if pkg.isInstalled {
                        Label(state.tr("已安装", "Installed"), systemImage: "checkmark.circle.fill")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.green)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.green.opacity(0.14), in: Capsule())
                    }
                    if !pkg.size.isEmpty {
                        Text(pkg.size)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                Text(pkg.description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer()

            HStack(spacing: 6) {
                if pkg.isInstalled {
                    Button(state.tr("重装/升级", "Reinstall")) {
                        state.installQpkgPackage(pkg.name)
                    }
                    .controlSize(.small)
                    .disabled(state.isRunningQpkgAction)

                    Button(state.tr("卸载", "Remove"), role: .destructive) {
                        state.removeQpkgPackage(pkg.name)
                    }
                    .controlSize(.small)
                    .disabled(state.isRunningQpkgAction)
                } else {
                    Button {
                        state.installQpkgPackage(pkg.name)
                    } label: {
                        Label(state.tr("安装", "Install"), systemImage: "arrow.down.circle.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(state.isRunningQpkgAction)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
    }

    private var bundledToolsList: some View {
        ScrollView {
            LazyVStack(spacing: 4) {
                ForEach(state.filteredBundledTools) { tool in
                    HStack(spacing: 10) {
                        Text(tool.name)
                            .font(.system(.callout, design: .monospaced).weight(.semibold))
                            .frame(width: 150, alignment: .leading)
                        Text(tool.category)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(.quaternary, in: Capsule())
                            .frame(width: 90, alignment: .leading)
                        Text(tool.description)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer()
                        Button(state.tr("在终端查看 --help", "Run --help")) {
                            state.selectedTab = .terminal
                            if !state.terminalSession.isActive {
                                state.startInteractiveTerminal()
                            }
                            Task {
                                try? await Task.sleep(nanoseconds: 500_000_000)
                                state.terminalSession.sendCommand("\(tool.name) --help 2>&1 | head -n 30")
                            }
                        }
                        .controlSize(.mini)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 6))
                }
            }
            .padding(12)
        }
    }
}

// MARK: - Module A: True Interactive PTY Terminal + Native macOS Terminal Launcher

struct TerminalOutputTextView: NSViewRepresentable {
    let text: String
    let scrollVersion: Int

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        scroll.drawsBackground = true
        scroll.backgroundColor = NSColor(calibratedRed: 0.06, green: 0.075, blue: 0.10, alpha: 1.0)

        let tv = NSTextView()
        tv.isEditable = false
        tv.isSelectable = true
        tv.isRichText = false
        tv.usesFindBar = true
        tv.font = NSFont.monospacedSystemFont(ofSize: 12.5, weight: .regular)
        tv.textColor = NSColor(calibratedRed: 0.90, green: 0.93, blue: 0.96, alpha: 1.0)
        tv.backgroundColor = NSColor(calibratedRed: 0.06, green: 0.075, blue: 0.10, alpha: 1.0)
        tv.textContainerInset = NSSize(width: 10, height: 10)
        tv.autoresizingMask = [.width]
        tv.isVerticallyResizable = true
        tv.isHorizontallyResizable = false
        tv.textContainer?.widthTracksTextView = true

        scroll.documentView = tv
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let tv = scroll.documentView as? NSTextView else { return }
        if tv.string != text {
            tv.string = text
        }
        tv.scrollToEndOfDocument(nil)
    }
}

struct InteractiveTerminalView: View {
    @EnvironmentObject var state: AppState
    @ObservedObject var session: InteractiveTerminalSession

    private var quickCommands: [(String, String)] {
        [
            (state.tr("磁盘空间", "Disk Space"), "df -h"),
            (state.tr("BerryCore 工具", "BerryCore Check"), "command -v qpkg curl git python3 bash; curl --version | sed 1q"),
            (state.tr("qpkg 精选", "qpkg Ports"), "qpkg ports | cat"),
            (state.tr("qpkg 已装", "qpkg Installed"), "qpkg list | cat"),
            (state.tr("Root 目录", "Root Data"), "ls -la /var/rootdata"),
            (state.tr("IP 地址", "Network IP"), "ifconfig | grep -E 'inet |flags='"),
            (state.tr("开机 Root 日志", "Root Boot Log"), "cat /tmp/root_install_x.log 2>/dev/null || echo 'No log'")
        ]
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(session.isActive ? Color.green : (session.isStarting ? Color.orange : Color.secondary))
                        .frame(width: 8, height: 8)
                    Text(session.isActive || session.isStarting ? session.statusText : state.tr("未启动交互会话", "Session idle"))
                        .font(.caption.weight(.semibold))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(.quaternary.opacity(0.6), in: Capsule())

                Toggle(state.tr("BerryCore 环境 (bash)", "BerryCore Env (bash)"), isOn: Binding(
                    get: { state.useBerryCoreEnvInConsole },
                    set: {
                        state.useBerryCoreEnvInConsole = $0
                        state.saveSettings()
                    }
                ))
                .toggleStyle(.checkbox)
                .controlSize(.small)
                .help(state.tr("启动交互终端时自动加载 BerryCore env.sh 并优先使用 bash", "Source BerryCore env.sh and use bash when starting a session"))

                Spacer()

                Button {
                    session.sendRaw("q")
                } label: {
                    Text(state.tr("退分页 (q)", "Quit Pager (q)"))
                        .font(.caption)
                }
                .controlSize(.small)
                .disabled(!session.isActive)
                .help(state.tr("如果某条命令进入了 less/more 分页状态 (END)，点此发送 q 立即退出", "Send 'q' to exit a stuck less/more pager"))

                Button {
                    session.sendCtrlC()
                } label: {
                    Text("Ctrl+C")
                        .font(.system(.caption, design: .monospaced).weight(.semibold))
                }
                .controlSize(.small)
                .disabled(!session.isActive)
                .help(state.tr("中断当前正在执行的命令 (SIGINT)", "Interrupt running command (SIGINT)"))

                Button {
                    session.sendCtrlD()
                } label: {
                    Text("Ctrl+D")
                        .font(.system(.caption, design: .monospaced))
                }
                .controlSize(.small)
                .disabled(!session.isActive)
                .help(state.tr("发送 EOF 退出当前子程序", "Send EOF"))

                Button(state.tr("清屏", "Clear")) {
                    session.clearOutput()
                }
                .controlSize(.small)

                Button {
                    state.startInteractiveTerminal()
                } label: {
                    Label(
                        session.isActive ? state.tr("重连会话", "Reconnect") : state.tr("启动终端", "Start Shell"),
                        systemImage: "arrow.clockwise"
                    )
                }
                .controlSize(.small)
                .disabled(!state.isConnected || session.isStarting)

                Button {
                    state.openNativeMacTerminal()
                } label: {
                    Label(state.tr("在 macOS 终端打开", "Open in Terminal.app"), systemImage: "macwindow.badge.plus")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(!state.isConnected)
                .help(state.tr(
                    "弹出原生 macOS Terminal.app 窗口直连设备（适合 vim / nano / top / mc / bcllm 等全屏交互工具）",
                    "Launch native macOS Terminal.app connected directly to the device (best for vim, nano, top, mc, bcllm)"
                ))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.bar)

            Divider()

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    Text(state.tr("快捷指令", "Quick"))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                    ForEach(quickCommands, id: \.0) { title, cmd in
                        Button(title) {
                            if !session.isActive {
                                state.startInteractiveTerminal()
                                Task {
                                    try? await Task.sleep(nanoseconds: 800_000_000)
                                    session.sendCommand(cmd)
                                }
                            } else {
                                session.sendCommand(cmd)
                            }
                        }
                        .controlSize(.mini)
                        .disabled(!state.isConnected)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            }

            Divider()

            TerminalOutputTextView(text: session.outputText, scrollVersion: session.scrollVersion)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()

            HStack(spacing: 8) {
                Text("root@bb10 #")
                    .font(.system(.callout, design: .monospaced).bold())
                    .foregroundStyle(session.isActive ? Color.green : .secondary)

                TextField(
                    state.tr(
                        "输入命令回车（支持持久 cd、↑/↓ 翻历史、Ctrl+C 中断；vim 等全屏程序点右上角在 macOS 终端打开）",
                        "Enter command (persistent cd, ↑/↓ history, Ctrl+C; use Open in Terminal.app for full-screen TUIs like vim)"
                    ),
                    text: $state.terminalInput
                )
                .textFieldStyle(.roundedBorder)
                .font(.system(.callout, design: .monospaced))
                .onSubmit {
                    state.sendInteractiveCommand()
                }
                .onKeyPress(.upArrow) {
                    state.recallPreviousTerminalHistory()
                    return .handled
                }
                .onKeyPress(.downArrow) {
                    state.recallNextTerminalHistory()
                    return .handled
                }

                Button(state.tr("发送", "Send")) {
                    state.sendInteractiveCommand()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(!state.isConnected)
            }
            .padding(10)
            .background(.bar)
        }
        .onAppear {
            if state.isConnected && !session.isActive && !session.isStarting {
                state.startInteractiveTerminal()
            }
        }
    }
}
