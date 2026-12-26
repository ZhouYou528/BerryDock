import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Root Content View

struct ContentView: View {
    @EnvironmentObject var state: AppState

    private var en: Bool { state.isEnglish }

    var body: some View {
        VStack(spacing: 0) {
            connectionToolbar
            Divider()

            HStack(spacing: 0) {
                sidebarView
                    .frame(width: 214)
                    .background(.windowBackground)

                Divider()

                ZStack(alignment: .bottom) {
                    Group {
                        switch state.selectedTab {
                        case .files:
                            FileManagerView()
                        case .apps:
                            AppCenterView()
                        case .qpkg:
                            QpkgStoreView()
                        case .device:
                            DeviceRootView()
                        case .terminal:
                            InteractiveTerminalView(session: state.terminalSession)
                        case .settings:
                            SettingsView()
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()

                    if let msg = state.toastMessage {
                        toastBanner(message: msg, isError: state.toastIsError)
                            .padding(.bottom, 16)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .animation(.easeInOut(duration: 0.2), value: state.toastMessage)
            }
        }
        .frame(minWidth: 980, minHeight: 640)
        .onAppear {
            state.updateWindowTitles()
            if state.settings.autoConnectOnLaunch {
                Task {
                    await state.connectAndLoad()
                }
            }
        }
    }

    private var connectionToolbar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Circle()
                    .fill(state.isConnected ? Color.green : (state.isConnecting ? Color.orange : Color.red.opacity(0.85)))
                    .frame(width: 9, height: 9)
                Text(state.isConnected
                     ? state.tr("已连接", "Connected")
                     : (state.isConnecting ? state.tr("连接中...", "Connecting...") : state.tr("未连接", "Disconnected")))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(state.isConnected ? .primary : .secondary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.quaternary.opacity(0.6), in: Capsule())

            HStack(spacing: 6) {
                Text("IP")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField(state.tr("设备局域网 IP", "Device LAN IP"), text: $state.config.host)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 132)
                    .onSubmit {
                        Task { await state.connectAndLoad() }
                    }

                Text(state.tr("端口", "Port"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("22", value: $state.config.port, format: .number)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 48)

                Button {
                    pickKeyFile()
                } label: {
                    Label(URL(fileURLWithPath: state.config.keyPath).lastPathComponent, systemImage: "key.fill")
                        .lineLimit(1)
                }
                .help(state.tr("当前私钥：", "SSH Key: ") + state.config.keyPath)
                .controlSize(.small)
            }

            Button {
                Task { await state.connectAndLoad() }
            } label: {
                if state.isConnecting {
                    HStack(spacing: 5) {
                        ProgressView().controlSize(.mini)
                        Text(state.tr("连接中...", "Connecting..."))
                    }
                } else {
                    Label(
                        state.isConnected ? state.tr("重新连接", "Reconnect") : state.tr("连接设备", "Connect"),
                        systemImage: "bolt.horizontal.fill"
                    )
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .disabled(state.isConnecting)

            Spacer()

            if !state.transfers.isEmpty {
                Button {
                    state.showTransfersPopover.toggle()
                } label: {
                    HStack(spacing: 5) {
                        if state.activeTransferCount > 0 {
                            ProgressView().controlSize(.mini)
                            Text(state.tr("传输中 (\(state.activeTransferCount))", "Transfers (\(state.activeTransferCount))"))
                        } else {
                            Image(systemName: "arrow.up.arrow.down.circle.fill")
                            Text(state.tr("传输记录 (\(state.transfers.count))", "History (\(state.transfers.count))"))
                        }
                    }
                    .font(.caption)
                }
                .controlSize(.small)
                .popover(isPresented: $state.showTransfersPopover, arrowEdge: .bottom) {
                    TransfersPopoverView()
                        .environmentObject(state)
                }
            }

            // Quick language toggle pill in toolbar
            Button {
                state.setLanguage(en ? .zh : .en)
            } label: {
                Text(en ? "中文" : "EN")
                    .font(.caption.weight(.semibold))
            }
            .controlSize(.small)
            .help(state.tr("切换为英文界面", "Switch to Chinese UI"))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private var sidebarView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(state.tr("BB10 设备管理", "BB10 Workbench"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.bottom, 2)

                    ForEach(SidebarTab.allCases) { tab in
                        let isSelected = state.selectedTab == tab
                        Button {
                            state.selectedTab = tab
                        } label: {
                            Label(tab.title(en: en), systemImage: tab.icon)
                                .font(.callout.weight(isSelected ? .semibold : .regular))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(
                                    isSelected ? Color.accentColor.opacity(0.18) : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 7)
                                )
                                .foregroundStyle(isSelected ? Color.accentColor : .primary)
                        }
                        .buttonStyle(.plain)
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(state.tr("常用目录直达", "Quick Folders"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.bottom, 2)

                    ForEach(Bookmark.presets) { bm in
                        let isCurrent = state.selectedTab == .files && state.currentPath == bm.path
                        Button {
                            state.selectedTab = .files
                            Task { await state.loadDirectory(bm.path) }
                        } label: {
                            Label(bm.title(en: en), systemImage: bm.icon)
                                .font(.callout)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    isCurrent ? Color.secondary.opacity(0.14) : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 6)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }

                if !state.deviceSummary.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(state.tr("设备信息", "Device Info"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(state.deviceModelName)
                            .font(.caption.bold())
                        Text(state.deviceSummary)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 8))
                }
            }
            .padding(10)
        }
    }

    private func toastBanner(message: String, isError: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(isError ? .red : .green)
            Text(message)
                .font(.callout)
                .lineLimit(2)
            Button {
                state.toastMessage = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.caption)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isError ? Color.red.opacity(0.4) : Color.green.opacity(0.35), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
    }

    private func pickKeyFile() {
        let panel = NSOpenPanel()
        panel.title = state.tr("选择 SSH 私钥文件 (如 id_rsa4x)", "Select SSH Private Key (e.g. id_rsa4x)")
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.showsHiddenFiles = true
        if panel.runModal() == .OK, let url = panel.url {
            state.config.keyPath = url.path
            state.saveConfig()
        }
    }
}

// MARK: - Transfers Popover

struct TransfersPopoverView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(state.tr("文件传输队列", "File Transfers"))
                    .font(.headline)
                Spacer()
                Button(state.tr("清空已完成", "Clear Finished")) {
                    state.clearFinishedTransfers()
                }
                .controlSize(.small)
            }
            Divider()

            if state.transfers.isEmpty {
                Text(state.tr("暂无传输记录", "No transfers yet"))
                    .foregroundStyle(.secondary)
                    .padding()
            } else {
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(state.transfers) { tr in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Image(systemName: tr.direction == .upload ? "arrow.up.circle.fill" : "arrow.down.circle.fill")
                                        .foregroundStyle(tr.isFailed ? .red : (tr.isCompleted ? .green : .accentColor))
                                    Text(tr.fileName)
                                        .font(.callout.weight(.medium))
                                        .lineLimit(1)
                                    Spacer()
                                    if !tr.isCompleted && !tr.isFailed {
                                        Button(state.tr("取消", "Cancel")) {
                                            state.cancelTransfer(tr.id)
                                        }
                                        .controlSize(.mini)
                                    }
                                }
                                if !tr.isCompleted && !tr.isFailed {
                                    ProgressView(value: tr.progress)
                                }
                                HStack {
                                    Text(tr.statusText)
                                        .font(.caption)
                                        .foregroundStyle(tr.isFailed ? .red : .secondary)
                                    Spacer()
                                    if !tr.speedFormatted.isEmpty && !tr.isCompleted && !tr.isFailed {
                                        Text(tr.speedFormatted)
                                            .font(.caption.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .padding(8)
                            .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
                .frame(maxHeight: 320)
            }
        }
        .padding(12)
        .frame(width: 360)
    }
}

// MARK: - Tab 1: File Manager

struct FileManagerView: View {
    @EnvironmentObject var state: AppState

    var selectedItems: [RemoteItem] {
        state.filteredItems.filter { state.selectedItemIDs.contains($0.id) }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button {
                    Task { await state.goUp() }
                } label: {
                    Image(systemName: "chevron.left")
                }
                .help(state.tr("返回上一级目录", "Parent Folder"))
                .disabled(state.currentPath == "/" || state.isLoadingFiles)

                Button {
                    Task { await state.loadDirectory(state.currentPath) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .help(state.tr("刷新当前目录", "Refresh"))
                .disabled(state.isLoadingFiles)

                TextField(state.tr("路径", "Path"), text: $state.editablePath)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.callout, design: .monospaced))
                    .onSubmit {
                        Task { await state.loadDirectory(state.editablePath) }
                    }

                TextField(state.tr("筛选文件名...", "Filter files..."), text: $state.searchText)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 150)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            // Action toolbar
            HStack(spacing: 8) {
                Button {
                    pickFilesToUpload()
                } label: {
                    Label(state.tr("上传文件", "Upload"), systemImage: "square.and.arrow.up")
                }
                .disabled(!state.isConnected)

                Button {
                    downloadSelected()
                } label: {
                    Label(state.tr("下载到 Mac", "Download"), systemImage: "square.and.arrow.down")
                }
                .disabled(selectedItems.filter { !$0.isDirectory }.isEmpty)

                Button {
                    state.newFolderName = ""
                    state.showNewFolderSheet = true
                } label: {
                    Label(state.tr("新建文件夹", "New Folder"), systemImage: "folder.badge.plus")
                }
                .disabled(!state.isConnected)

                if let single = selectedItems.first, selectedItems.count == 1 {
                    if !single.isDirectory {
                        Button {
                            Task { await state.openRemoteTextEditor(for: single) }
                        } label: {
                            Label(state.tr("在线编辑", "Edit"), systemImage: "doc.text.magnifyingglass")
                        }
                        .disabled(state.isLoadingEditor)
                        .help(state.tr("直接在 BerryDock 内编辑此文本/配置文件并保存回手机", "Edit text/config file directly and save back to device"))

                        if single.isPreviewableOnMac {
                            Button {
                                state.previewFileOnMac(single)
                            } label: {
                                Label(state.tr("Mac 预览", "Preview"), systemImage: "eye")
                            }
                            .disabled(state.isPreviewingFile)
                        }

                        if single.isZipFile {
                            Button {
                                Task { await state.extractRemoteZip(single) }
                            } label: {
                                Label(state.tr("手机端解压", "Unzip"), systemImage: "doc.zipper")
                            }
                        }
                    }

                    Button {
                        state.renamingItem = single
                        state.renameText = single.name
                    } label: {
                        Label(state.tr("重命名", "Rename"), systemImage: "pencil")
                    }

                    if single.isBarFile {
                        Button {
                            state.installRemoteBar(single)
                        } label: {
                            Label(state.tr("安装此 .bar", "Install .bar"), systemImage: "shippingbox.fill")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }

                Spacer()

                Button(role: .destructive) {
                    state.pendingDeleteItems = selectedItems
                    state.showDeleteConfirm = true
                } label: {
                    Label(state.tr("删除", "Delete"), systemImage: "trash")
                }
                .disabled(selectedItems.isEmpty)
            }
            .controlSize(.small)
            .padding(.horizontal, 12)
            .padding(.bottom, 8)

            Divider()

            ZStack {
                if !state.isConnected && state.items.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "wifi.exclamationmark")
                            .font(.system(size: 36))
                            .foregroundStyle(.secondary)
                        Text(state.tr("尚未连接到 BlackBerry 10 设备", "Not Connected to a BlackBerry 10 Device"))
                            .font(.headline)
                        Text(state.tr("确认 BB10 设备与 Mac 在同一 Wi-Fi 后，点击顶部「连接设备」", "Ensure your BB10 device and Mac are on the same Wi-Fi, then click Connect"))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Table(state.filteredItems, selection: $state.selectedItemIDs) {
                        TableColumn(state.tr("名称", "Name")) { item in
                            HStack(spacing: 8) {
                                Image(systemName: item.iconName)
                                    .foregroundStyle(item.isDirectory ? .blue : (item.isBarFile ? .purple : .secondary))
                                    .frame(width: 18)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.name)
                                        .lineLimit(1)
                                    if let target = item.symlinkTarget {
                                        Text("→ \(target)")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .contentShape(Rectangle())
                            .onTapGesture(count: 2) {
                                handleDoubleClick(item)
                            }
                        }
                        .width(min: 220, ideal: 340)

                        TableColumn(state.tr("大小", "Size")) { item in
                            Text(item.formattedSize)
                                .font(.callout.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        .width(min: 70, ideal: 90, max: 110)

                        TableColumn(state.tr("权限", "Permissions")) { item in
                            Text(item.permissions)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        .width(min: 85, ideal: 95, max: 110)

                        TableColumn(state.tr("修改时间", "Modified")) { item in
                            Text(item.modified)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .width(min: 95, ideal: 115, max: 130)
                    }
                    .contextMenu(forSelectionType: String.self) { ids in
                        let targets = state.filteredItems.filter { ids.contains($0.id) }
                        if targets.count == 1, let item = targets.first {
                            if item.isDirectory {
                                Button(state.tr("打开文件夹", "Open Folder")) {
                                    Task { await state.loadDirectory(item.fullPath) }
                                }
                            } else {
                                Button(state.tr("在线编辑文本...", "Edit Text...")) {
                                    Task { await state.openRemoteTextEditor(for: item) }
                                }
                                if item.isPreviewableOnMac {
                                    Button(state.tr("在 Mac 上预览", "Preview on Mac")) {
                                        state.previewFileOnMac(item)
                                    }
                                }
                                if item.isZipFile {
                                    Button(state.tr("解压到当前目录", "Unzip Here")) {
                                        Task { await state.extractRemoteZip(item) }
                                    }
                                }
                                Button(state.tr("下载到 Mac...", "Download to Mac...")) {
                                    downloadSingleWithSavePanel(item)
                                }
                                if item.isBarFile {
                                    Button(state.tr("直接安装此 .bar", "Install .bar")) {
                                        state.installRemoteBar(item)
                                    }
                                }
                            }
                            Button(state.tr("重命名...", "Rename...")) {
                                state.renamingItem = item
                                state.renameText = item.name
                            }
                            Button(state.tr("复制完整路径", "Copy Full Path")) {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(item.fullPath, forType: .string)
                                state.showToast(state.tr("已复制路径：", "Copied path: ") + item.fullPath)
                            }
                            Divider()
                        }
                        if !targets.isEmpty {
                            Button(state.tr("删除所选 (\(targets.count))", "Delete Selected (\(targets.count))"), role: .destructive) {
                                state.pendingDeleteItems = targets
                                state.showDeleteConfirm = true
                            }
                        }
                    } primaryAction: { ids in
                        if let firstID = ids.first,
                           let item = state.filteredItems.first(where: { $0.id == firstID }) {
                            handleDoubleClick(item)
                        }
                    }
                }

                if state.isLoadingFiles {
                    ProgressView(state.tr("读取目录中...", "Loading directory..."))
                        .padding(16)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                }

                if state.isFileDropTargeted {
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [8]))
                        .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                        .overlay {
                            VStack(spacing: 8) {
                                Image(systemName: "arrow.up.doc.fill")
                                    .font(.system(size: 36))
                                    .foregroundStyle(Color.accentColor)
                                Text(state.tr("松开鼠标上传到 \(state.currentPath)", "Drop files to upload to \(state.currentPath)"))
                                    .font(.headline)
                            }
                        }
                        .padding(12)
                }
            }
            .onDrop(of: [.fileURL], isTargeted: $state.isFileDropTargeted) { providers in
                handleFileDrop(providers: providers, asBarInstall: false)
            }

            HStack {
                Text(state.tr(
                    "共 \(state.filteredItems.count) 项  ·  支持直接从访达拖入文件上传，双击文本可在线编辑",
                    "\(state.filteredItems.count) items  ·  Drag & drop from Finder to upload; double-click text files to edit"
                ))
                .font(.caption)
                .foregroundStyle(.secondary)
                Spacer()
                if state.currentPath == "/var/rootdata" {
                    Label(
                        state.tr("系统 Root 目录：请勿删除 installer / use.* 等核心文件", "Root directory: do not delete installer / use.* core files"),
                        systemImage: "exclamationmark.shield.fill"
                    )
                    .font(.caption)
                    .foregroundStyle(.orange)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.bar)
        }
        .sheet(isPresented: $state.showNewFolderSheet) {
            VStack(alignment: .leading, spacing: 12) {
                Text(state.tr("在 \(state.currentPath) 新建文件夹", "New Folder in \(state.currentPath)"))
                    .font(.headline)
                TextField(state.tr("文件夹名称", "Folder name"), text: $state.newFolderName)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit {
                        let name = state.newFolderName
                        state.showNewFolderSheet = false
                        Task { await state.createFolder(name: name) }
                    }
                HStack {
                    Spacer()
                    Button(state.tr("取消", "Cancel")) { state.showNewFolderSheet = false }
                    Button(state.tr("创建", "Create")) {
                        let name = state.newFolderName
                        state.showNewFolderSheet = false
                        Task { await state.createFolder(name: name) }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(state.newFolderName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .padding(20)
            .frame(width: 360)
        }
        .sheet(item: $state.renamingItem) { item in
            VStack(alignment: .leading, spacing: 12) {
                Text(state.tr("重命名「\(item.name)」", "Rename \"\(item.name)\""))
                    .font(.headline)
                TextField(state.tr("新名称", "New name"), text: $state.renameText)
                    .textFieldStyle(.roundedBorder)
                HStack {
                    Spacer()
                    Button(state.tr("取消", "Cancel")) { state.renamingItem = nil }
                    Button(state.tr("确定", "Rename")) {
                        let target = item
                        let next = state.renameText
                        state.renamingItem = nil
                        Task { await state.renameItem(target, to: next) }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(state.renameText.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .padding(20)
            .frame(width: 360)
        }
        .sheet(isPresented: $state.showFileEditorSheet) {
            RemoteTextEditorSheet()
                .environmentObject(state)
        }
        .alert(state.tr("确认删除所选项目？", "Delete Selected Items?"), isPresented: $state.showDeleteConfirm) {
            Button(state.tr("取消", "Cancel"), role: .cancel) {}
            Button(state.tr("永久删除", "Delete Permanently"), role: .destructive) {
                let targets = state.pendingDeleteItems
                Task { await state.deleteItems(targets) }
            }
        } message: {
            let hasProtected = state.pendingDeleteItems.contains { $0.isProtectedRootFile }
            if hasProtected {
                Text(state.tr(
                    "⚠️ 警告：所选项目中包含维持 Root 运行的核心文件（如 installer / use.*），删除可能导致 Root 或 SSH 失效！确定要删除吗？",
                    "⚠️ Warning: Selection includes core AutoRoot files (installer / use.*). Deleting them may break Root or SSH access!"
                ))
            } else {
                Text(state.tr(
                    "将从手机永久删除 \(state.pendingDeleteItems.count) 个项目（无法恢复）：\n\(state.pendingDeleteItems.prefix(5).map(\.name).joined(separator: "、"))",
                    "Permanently delete \(state.pendingDeleteItems.count) item(s) from device:\n\(state.pendingDeleteItems.prefix(5).map(\.name).joined(separator: ", "))"
                ))
            }
        }
    }

    private func handleDoubleClick(_ item: RemoteItem) {
        if item.isDirectory || item.isSymlink {
            Task { await state.loadDirectory(item.fullPath) }
        } else if item.isBarFile {
            state.installRemoteBar(item)
        } else if item.isEditableTextFile {
            Task { await state.openRemoteTextEditor(for: item) }
        } else if item.isPreviewableOnMac {
            state.previewFileOnMac(item)
        } else {
            downloadSingleWithSavePanel(item)
        }
    }

    private func pickFilesToUpload() {
        let panel = NSOpenPanel()
        panel.title = state.tr("选择要上传到 \(state.currentPath) 的文件", "Select Files to Upload to \(state.currentPath)")
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        if panel.runModal() == .OK {
            state.uploadURLs(panel.urls)
        }
    }

    private func downloadSelected() {
        let files = selectedItems.filter { !$0.isDirectory }
        guard !files.isEmpty else { return }
        if files.count == 1, let single = files.first {
            downloadSingleWithSavePanel(single)
        } else {
            let panel = NSOpenPanel()
            panel.title = state.tr("选择保存到 Mac 的目标文件夹", "Choose Destination Folder on Mac")
            panel.canChooseFiles = false
            panel.canChooseDirectories = true
            panel.canCreateDirectories = true
            if panel.runModal() == .OK, let dir = panel.url {
                for f in files {
                    state.downloadItem(f, toLocalURL: dir.appendingPathComponent(f.name))
                }
            }
        }
    }

    private func downloadSingleWithSavePanel(_ item: RemoteItem) {
        let panel = NSSavePanel()
        panel.title = state.tr("保存文件到 Mac", "Save File to Mac")
        panel.nameFieldStringValue = item.name
        if panel.runModal() == .OK, let url = panel.url {
            state.downloadItem(item, toLocalURL: url)
        }
    }

    private func handleFileDrop(providers: [NSItemProvider], asBarInstall: Bool) -> Bool {
        guard state.isConnected else {
            state.showToast(state.tr("请先连接 BB10 设备再拖入文件", "Connect to a BB10 device before dropping files"), isError: true)
            return false
        }
        var handled = false
        for provider in providers {
            if provider.canLoadObject(ofClass: URL.self) {
                handled = true
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    if let url {
                        Task { @MainActor in
                            if asBarInstall {
                                state.enqueueBarInstalls([url])
                            } else {
                                state.uploadURLs([url])
                            }
                        }
                    }
                }
            }
        }
        return handled
    }
}

// MARK: - .bar, BerryCore & Addon Installer View

struct BarInstallerView: View {
    @EnvironmentObject var state: AppState

    private var en: Bool { state.isEnglish }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(state.tr("未签名 .bar 应用手动安装", "Unsigned .bar App Installer"))
                            .font(.title2.bold())
                        Text(state.tr(
                            "上传到 /var/rootdata → 设置权限 → 提交系统 PPS 安装器 → 等待完成并自动清理临时包",
                            "Uploads to /var/rootdata → sets permissions → submits native PPS job → auto-cleans temp package"
                        ))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle(state.tr("安装后自动清理临时 .bar", "Auto-clean temp .bar"), isOn: Binding(
                        get: { state.autoCleanupBar },
                        set: {
                            state.autoCleanupBar = $0
                            state.saveSettings()
                        }
                    ))
                    .toggleStyle(.switch)
                }

                // Drop Zone
                ZStack {
                    RoundedRectangle(cornerRadius: 14)
                        .strokeBorder(
                            state.isBarDropTargeted ? Color.accentColor : Color.secondary.opacity(0.35),
                            style: StrokeStyle(lineWidth: 2, dash: [8, 6])
                        )
                        .background(
                            (state.isBarDropTargeted ? Color.accentColor.opacity(0.10) : Color.secondary.opacity(0.05)),
                            in: RoundedRectangle(cornerRadius: 14)
                        )

                    VStack(spacing: 12) {
                        Image(systemName: "shippingbox.and.arrow.backward.fill")
                            .font(.system(size: 40))
                            .foregroundStyle(Color.accentColor)
                        Text(state.tr("将 .bar 安装包拖到这里，或点击下方按钮选择", "Drop .bar packages here or click below to browse"))
                            .font(.headline)
                        Text(state.tr("支持多选批量安装 · 无需 Sachesi / Windows 工具", "Batch install supported · No Sachesi or Windows PC needed"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Button {
                            pickBarFiles()
                        } label: {
                            Label(state.tr("选择 .bar 文件并立即安装", "Select .bar Files to Install"), systemImage: "plus.circle.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(!state.isConnected)
                    }
                    .padding(28)
                }
                .frame(minHeight: 180)
                .onDrop(of: [.fileURL], isTargeted: $state.isBarDropTargeted) { providers in
                    guard state.isConnected else {
                        state.showToast(state.tr("请先连接 BB10 设备", "Connect to a BB10 device first"), isError: true)
                        return false
                    }
                    for provider in providers where provider.canLoadObject(ofClass: URL.self) {
                        _ = provider.loadObject(ofClass: URL.self) { url, _ in
                            if let url {
                                Task { @MainActor in
                                    state.enqueueBarInstalls([url])
                                }
                            }
                        }
                    }
                    return true
                }

                if !state.barJobs.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(state.tr("安装任务记录", "Installation Queue"))
                                .font(.headline)
                            Spacer()
                            Button(state.tr("清空已完成", "Clear Finished")) {
                                state.barJobs.removeAll { $0.isFinished }
                            }
                            .controlSize(.small)
                        }

                        ForEach(state.barJobs) { job in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    stageIcon(job.stage)
                                    Text(job.fileName)
                                        .font(.callout.weight(.semibold))
                                    Spacer()
                                    Text(job.stage.title(en: en))
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(stageColor(job.stage))
                                }

                                if job.stage == .uploading {
                                    ProgressView(value: job.uploadProgress)
                                } else if job.stage == .triggering || job.stage == .installing || job.stage == .cleaning {
                                    ProgressView()
                                        .progressViewStyle(.linear)
                                }

                                HStack {
                                    Text(job.detail)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                    Spacer()
                                    if !job.speedText.isEmpty && job.stage == .uploading {
                                        Text(job.speedText)
                                            .font(.caption.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .padding(12)
                            .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }

                Divider()

                // BerryCore 1-Click Installer
                GroupBox {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 8) {
                                    Text(state.tr("BerryCore 一键安装 / 升级", "BerryCore 1-Click Installer"))
                                        .font(.headline)
                                    if state.isBerryCoreInstalled {
                                        Label(
                                            state.berryCoreVersion.isEmpty
                                                ? state.tr("已安装", "Installed")
                                                : state.tr("已安装 v\(state.berryCoreVersion)", "Installed v\(state.berryCoreVersion)"),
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
                                    "上传 300 MB 离线包 → 匹配 Term49 环境执行 install.sh -y → 实时查看日志 → 自动清理临时 zip",
                                    "Uploads 300 MB bundle → runs install.sh -y with Term49 profile → streams progress → cleans temp zips"
                                ))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }

                        HStack(spacing: 8) {
                            Text(state.tr("本地目录", "Local Folder"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            TextField(state.tr("包含 berrycore.zip 和 install.sh 的目录", "Folder containing berrycore.zip and install.sh"), text: $state.berryCoreFolderPath)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(.caption, design: .monospaced))
                            Button(state.tr("选择目录...", "Choose...")) {
                                pickBerryCoreFolder()
                            }
                            .controlSize(.small)
                            .disabled(state.isInstallingBerryCore)
                        }

                        HStack {
                            Toggle(state.tr("装完自动清理手机上 600 MB 临时 zip", "Auto-clean 600 MB temp zips on device"), isOn: Binding(
                                get: { state.autoCleanupBerryCoreZip },
                                set: {
                                    state.autoCleanupBerryCoreZip = $0
                                    state.saveSettings()
                                }
                            ))
                            .font(.caption)
                            .toggleStyle(.switch)
                            .disabled(state.isInstallingBerryCore)
                            Spacer()
                            if state.isInstallingBerryCore {
                                Button(state.tr("取消安装", "Cancel"), role: .destructive) {
                                    state.cancelBerryCoreInstall()
                                }
                                .controlSize(.small)
                            }
                            Button {
                                state.installBerryCoreOneClick()
                            } label: {
                                if state.isInstallingBerryCore {
                                    HStack(spacing: 5) {
                                        ProgressView().controlSize(.mini)
                                        Text(state.tr("安装进行中...", "Installing..."))
                                    }
                                } else {
                                    Label(
                                        state.isBerryCoreInstalled
                                            ? state.tr("重新安装 / 升级 BerryCore", "Reinstall / Upgrade BerryCore")
                                            : state.tr("一键上传并安装 BerryCore", "Upload & Install BerryCore"),
                                        systemImage: "arrow.down.app.fill"
                                    )
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(!state.isConnected || state.isInstallingBerryCore)
                        }

                        if !state.berryCoreStage.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(state.berryCoreStage)
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(state.berryCoreStage.contains("失败") || state.berryCoreStage.contains("Failed") ? .red : .primary)
                                    Spacer()
                                    if state.isInstallingBerryCore && !state.berryCoreSpeedText.isEmpty && state.berryCoreUploadProgress < 1.0 {
                                        Text("\(Int(state.berryCoreUploadProgress * 100))% · \(state.berryCoreSpeedText)")
                                            .font(.caption.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                if state.isInstallingBerryCore {
                                    if state.berryCoreUploadProgress > 0 && state.berryCoreUploadProgress < 1.0 {
                                        ProgressView(value: state.berryCoreUploadProgress)
                                    } else {
                                        ProgressView().progressViewStyle(.linear)
                                    }
                                }
                            }
                        }

                        if !state.berryCoreLog.isEmpty {
                            ScrollViewReader { proxy in
                                ScrollView {
                                    Text(state.berryCoreLog)
                                        .font(.system(.caption2, design: .monospaced))
                                        .textSelection(.enabled)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .id("bc_log_end")
                                }
                                .frame(height: 180)
                                .padding(8)
                                .background(Color.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 6))
                                .onChange(of: state.berryCoreLog.count) { _, _ in
                                    proxy.scrollTo("bc_log_end", anchor: .bottom)
                                }
                            }
                        }
                    }
                    .padding(6)
                }

                Divider()

                // System Addon .zip Installer
                GroupBox {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(state.tr("AutoRoot 系统插件安装 (.zip)", "AutoRoot System Addon Installer (.zip)"))
                                    .font(.headline)
                                Text(state.tr(
                                    "调用手机内置 /var/rootdata/installer 安装 bb10.root.sx 发布的系统插件包（如 volte.zip 等）",
                                    "Runs /var/rootdata/installer for bb10.root.sx system addon bundles (e.g. volte.zip)"
                                ))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                pickAddonZip()
                            } label: {
                                if state.isInstallingAddon {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Label(state.tr("选择 .zip 插件包", "Select Addon .zip"), systemImage: "doc.zipper")
                                }
                            }
                            .disabled(!state.isConnected || state.isInstallingAddon)
                        }

                        if !state.addonInstallLog.isEmpty {
                            ScrollView {
                                Text(state.addonInstallLog)
                                    .font(.system(.caption, design: .monospaced))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .frame(maxHeight: 130)
                            .padding(8)
                            .background(Color.black.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
                        }
                    }
                    .padding(6)
                }
            }
            .padding(20)
        }
    }

    @ViewBuilder
    private func stageIcon(_ stage: BarInstallStage) -> some View {
        switch stage {
        case .succeeded:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .failed:
            Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
        default:
            Image(systemName: "shippingbox.fill").foregroundStyle(Color.accentColor)
        }
    }

    private func stageColor(_ stage: BarInstallStage) -> Color {
        switch stage {
        case .succeeded: return .green
        case .failed: return .red
        default: return .accentColor
        }
    }

    private func pickBarFiles() {
        let panel = NSOpenPanel()
        panel.title = state.tr("选择要安装的 .bar 应用包", "Select .bar Packages to Install")
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [UTType(filenameExtension: "bar") ?? .data]
        if panel.runModal() == .OK {
            state.enqueueBarInstalls(panel.urls)
        }
    }

    private func pickBerryCoreFolder() {
        let panel = NSOpenPanel()
        panel.title = state.tr("选择包含 berrycore.zip 和 install.sh 的文件夹", "Select Folder Containing berrycore.zip and install.sh")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            state.berryCoreFolderPath = url.path
            state.saveSettings()
        }
    }

    private func pickAddonZip() {
        let panel = NSOpenPanel()
        panel.title = state.tr("选择 AutoRoot 系统插件 (.zip)", "Select AutoRoot System Addon (.zip)")
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.zip]
        if panel.runModal() == .OK, let url = panel.url {
            state.installAddonZip(url)
        }
    }
}

// MARK: - Device & Root Tools View

struct DeviceRootView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text(state.tr("设备状态与 AutoRoot 管理", "Device Status & AutoRoot"))
                        .font(.title2.bold())
                    Spacer()
                    Button {
                        Task { await state.optimizeSshdUseDnsNo() }
                    } label: {
                        if state.isOptimizingSsh {
                            HStack(spacing: 5) {
                                ProgressView().controlSize(.mini)
                                Text(state.tr("优化中...", "Optimizing..."))
                            }
                        } else if state.isSshFastEnabled {
                            Label(state.tr("SSH 已加速", "SSH Optimized"), systemImage: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                        } else {
                            Label(state.tr("加速 SSH (关 UseDNS)", "Speed Up SSH (UseDNS no)"), systemImage: "hare.fill")
                        }
                    }
                    .help(state.tr(
                        "在手机 /var/etc/ssh/sshd_config 中加入 UseDNS no，消除老版 OpenSSH 反向 DNS 卡顿",
                        "Adds 'UseDNS no' to /var/etc/ssh/sshd_config to eliminate reverse-DNS handshake stalls"
                    ))
                    .disabled(!state.isConnected || state.isSshFastEnabled || state.isOptimizingSsh)

                    Button {
                        Task { await state.loadDeviceInfo() }
                    } label: {
                        if state.isLoadingDevice {
                            HStack(spacing: 5) {
                                ProgressView().controlSize(.mini)
                                Text(state.tr("刷新中...", "Refreshing..."))
                            }
                        } else {
                            Label(state.tr("刷新状态", "Refresh"), systemImage: "arrow.clockwise")
                        }
                    }
                    .disabled(!state.isConnected || state.isLoadingDevice)

                    Button(role: .destructive) {
                        state.showRebootConfirm = true
                    } label: {
                        Label(state.tr("重启设备", "Reboot Device"), systemImage: "power")
                    }
                    .disabled(!state.isConnected)
                }

                // Storage & NVRAM Backup
                HStack(alignment: .top, spacing: 14) {
                    GroupBox(state.tr("存储空间概览", "Storage Overview")) {
                        VStack(alignment: .leading, spacing: 10) {
                            if state.diskUsages.isEmpty {
                                Text(state.isConnected ? state.tr("暂无数据，点击刷新", "No data — click Refresh") : state.tr("请先连接设备", "Not connected"))
                                    .foregroundStyle(.secondary)
                                    .font(.caption)
                            } else {
                                ForEach(state.diskUsages) { disk in
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack {
                                            Text(disk.mountPoint)
                                                .font(.system(.caption, design: .monospaced).weight(.semibold))
                                            Spacer()
                                            Text(state.tr(
                                                "已用 \(disk.used) / \(disk.size)（剩 \(disk.avail)）",
                                                "Used \(disk.used) / \(disk.size) (\(disk.avail) free)"
                                            ))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        }
                                        ProgressView(value: min(1.0, max(0.0, disk.capacityPercent)))
                                            .tint(disk.capacityPercent > 0.85 ? .orange : .accentColor)
                                    }
                                }
                            }
                        }
                        .padding(6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    GroupBox(state.tr("NVRAM 基带备份", "NVRAM Baseband Backup")) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(state.tr("手机已存档：\(state.nvramFiles.count) 份", "Backups on device: \(state.nvramFiles.count)"))
                                .font(.callout.weight(.medium))
                            if !state.nvramFiles.isEmpty {
                                Text(state.nvramFiles.prefix(4).joined(separator: "\n"))
                                    .font(.system(.caption2, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            } else {
                                Text(state.tr("开启下方 backup.nvram 后每次开机自动生成", "Enable backup.nvram below to auto-save on boot"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 4)
                            Button {
                                pickBackupFolderAndPullNvram()
                            } label: {
                                if state.isBackingUpNvram {
                                    HStack(spacing: 5) {
                                        ProgressView().controlSize(.mini)
                                        Text(state.tr("拉取备份中...", "Pulling Backups..."))
                                    }
                                } else {
                                    Label(state.tr("一键拉取备份到 Mac", "Pull Backups to Mac"), systemImage: "externaldrive.badge.plus")
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(!state.isConnected || state.nvramFiles.isEmpty || state.isBackingUpNvram)
                        }
                        .padding(6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(width: 290)
                }

                // Root Flags
                GroupBox(state.tr("AutoRoot 开关（/var/rootdata/，修改后重启设备生效）", "AutoRoot Flags (/var/rootdata/, reboot to apply)")) {
                    VStack(spacing: 10) {
                        flagRow(
                            title: state.tr("use.root（应用级 Root 提权）", "use.root (App-level Root Elevation)"),
                            subtitle: state.tr("允许 Term49 等终端通过 u_root / __root 获取 root 权限", "Allows Term49 and local tools to elevate via u_root / __root"),
                            binding: Binding(
                                get: { state.rootFlags.useRoot },
                                set: { val in Task { await state.setRootFlag(fileName: "use.root", enabled: val) } }
                            )
                        )
                        Divider()
                        flagRow(
                            title: state.tr("use.sshd（开机自启 SSH 服务）", "use.sshd (Auto-start SSH Server on Boot)"),
                            subtitle: state.tr("BerryDock 连接所必需。关闭后下次重启将无法通过本软件连接！", "Required for BerryDock SSH connection. Disabling blocks remote access after reboot!"),
                            binding: Binding(
                                get: { state.rootFlags.useSshd },
                                set: { val in
                                    if !val {
                                        state.showSshDisableConfirm = true
                                    } else {
                                        Task { await state.setRootFlag(fileName: "use.sshd", enabled: true) }
                                    }
                                }
                            )
                        )
                        Divider()
                        flagRow(
                            title: state.tr("use.berrycore（启用 BerryCore 信任路径）", "use.berrycore (BerryCore PathTrust)"),
                            subtitle: state.tr("安装或运行 BerryCore 命令行工具包时必须开启并重启", "Required for executing BerryCore binaries and qpkg tools"),
                            binding: Binding(
                                get: { state.rootFlags.useBerryCore },
                                set: { val in Task { await state.setRootFlag(fileName: "use.berrycore", enabled: val) } }
                            )
                        )
                        Divider()
                        flagRow(
                            title: state.tr("backup.nvram（开机自动备份基带 NVRAM）", "backup.nvram (Auto NVRAM Backup)"),
                            subtitle: state.tr("保留首份 + 最近 3 份备份在 downloads/nvram 目录", "Keeps initial + 3 latest NVRAM dumps under downloads/nvram"),
                            binding: Binding(
                                get: { state.rootFlags.backupNvram },
                                set: { val in Task { await state.setRootFlag(fileName: "backup.nvram", enabled: val) } }
                            )
                        )
                        Divider()
                        flagRow(
                            title: state.tr("run.silent（隐藏开机 Root 成功通知）", "run.silent (Hide Boot Root Notification)"),
                            subtitle: state.tr("开启后 BlackBerry Hub 不再弹出 Root 已安装提示", "Suppresses the root notification banner in BlackBerry Hub on boot"),
                            binding: Binding(
                                get: { state.rootFlags.runSilent },
                                set: { val in Task { await state.setRootFlag(fileName: "run.silent", enabled: val) } }
                            )
                        )
                    }
                    .padding(6)
                }

                // stop.services editor
                GroupBox(state.tr("后台精简服务列表（/var/rootdata/stop.services）", "Stopped Background Services (/var/rootdata/stop.services)")) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(state.tr(
                                "每行一个服务名，# 开头为注释；开机 Root 初始化时会自动终止这些废弃/耗电进程。",
                                "One service name per line (# for comments). Automatically terminated during boot initialization."
                            ))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            Spacer()
                            Button {
                                Task { await state.saveStopServices() }
                            } label: {
                                if state.isSavingStopServices {
                                    HStack(spacing: 5) {
                                        ProgressView().controlSize(.mini)
                                        Text(state.tr("保存中...", "Saving..."))
                                    }
                                } else {
                                    Text(state.tr("保存修改", "Save Changes"))
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .disabled(!state.isConnected || state.isSavingStopServices)
                        }
                        TextEditor(text: $state.stopServicesText)
                            .font(.system(.callout, design: .monospaced))
                            .frame(height: 150)
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(Color.secondary.opacity(0.25), lineWidth: 1)
                            )
                    }
                    .padding(6)
                }
            }
            .padding(20)
        }
        .alert(state.tr("确认重启 BlackBerry 10 设备？", "Reboot BlackBerry 10 Device?"), isPresented: $state.showRebootConfirm) {
            Button(state.tr("取消", "Cancel"), role: .cancel) {}
            Button(state.tr("立即重启", "Reboot Now"), role: .destructive) {
                Task { await state.rebootPhone() }
            }
        } message: {
            Text(state.tr(
                "设备将通过 QNX shutdown 立即重启，当前 SSH 连接会断开，约 1~2 分钟开机后可重新点击「连接设备」。",
                "The device will reboot immediately via QNX shutdown. SSH will disconnect; reconnect after ~1–2 minutes."
            ))
        }
        .alert(state.tr("确定关闭 use.sshd？", "Disable use.sshd?"), isPresented: $state.showSshDisableConfirm) {
            Button(state.tr("取消", "Cancel"), role: .cancel) {}
            Button(state.tr("确认关闭", "Disable"), role: .destructive) {
                Task { await state.setRootFlag(fileName: "use.sshd", enabled: false) }
            }
        } message: {
            Text(state.tr(
                "关闭 use.sshd 后，下次重启设备将不再启动 SSH，本软件将无法连接（以后需在手机 Term49 里执行 u_root && touch /var/rootdata/use.sshd 并重启才能重新开启）。",
                "Disabling use.sshd prevents SSH from starting on next boot, locking BerryDock out until re-enabled locally in Term49."
            ))
        }
    }

    private func flagRow(title: String, subtitle: String, binding: Binding<Bool>) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.callout.weight(.medium))
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("", isOn: binding)
                .labelsHidden()
                .toggleStyle(.switch)
                .disabled(!state.isConnected)
        }
    }

    private func pickBackupFolderAndPullNvram() {
        let panel = NSOpenPanel()
        panel.title = state.tr("选择保存 NVRAM 备份的目录", "Choose Folder to Save NVRAM Backups")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        let defaultDir = URL(fileURLWithPath: (state.settings.defaultBackupFolder as NSString).expandingTildeInPath)
        if FileManager.default.fileExists(atPath: defaultDir.path) {
            panel.directoryURL = defaultDir
        }
        if panel.runModal() == .OK, let url = panel.url {
            Task { await state.backupNvramToMac(destinationFolder: url) }
        }
    }
}
