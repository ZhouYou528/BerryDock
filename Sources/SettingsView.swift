import SwiftUI
import AppKit

// MARK: - App Settings View (Bilingual zh / en)

struct SettingsView: View {
    @EnvironmentObject var state: AppState

    private var en: Bool { state.isEnglish }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(state.tr("应用设置", "Settings"))
                            .font(.title2.bold())
                        Text(state.tr(
                            "自定义 BerryDock 界面语言、默认连接参数、本地目录与行为偏好",
                            "Customize interface language, default SSH connection, local folders, and app behavior"
                        ))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    }
                    Spacer()
                }

                // 1. Language & Appearance
                GroupBox(state.tr("界面语言 / Language", "Interface Language")) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(state.tr("显示语言", "Display Language"))
                                    .font(.callout.weight(.medium))
                                Text(state.tr(
                                    "切换后立即全局生效，无需重启 BerryDock",
                                    "Applies immediately across the entire app — no restart required"
                                ))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Picker("", selection: Binding(
                                get: { state.settings.language },
                                set: { state.setLanguage($0) }
                            )) {
                                ForEach(AppLanguage.allCases) { lang in
                                    Text(lang.displayName(en: en)).tag(lang)
                                }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            .frame(width: 280)
                        }

                        HStack(spacing: 6) {
                            Image(systemName: "globe")
                                .foregroundStyle(Color.accentColor)
                            Text(state.tr(
                                "当前界面语言：简体中文",
                                "Active UI Language: English"
                            ))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                    }
                    .padding(8)
                }

                // 2. Connection & SSH Defaults
                GroupBox(state.tr("连接与 SSH 默认参数", "Connection & SSH Defaults")) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(state.tr("设备局域网 IP", "Device LAN IP"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                TextField("192.168.1.100", text: $state.config.host)
                                    .textFieldStyle(.roundedBorder)
                                    .onChange(of: state.config.host) { _, _ in state.saveConfig() }
                            }
                            .frame(width: 180)

                            VStack(alignment: .leading, spacing: 4) {
                                Text(state.tr("SSH 端口", "SSH Port"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                TextField("22", value: $state.config.port, format: .number)
                                    .textFieldStyle(.roundedBorder)
                                    .onChange(of: state.config.port) { _, _ in state.saveConfig() }
                            }
                            .frame(width: 80)

                            VStack(alignment: .leading, spacing: 4) {
                                Text(state.tr("用户名", "Username"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                TextField("root", text: $state.config.user)
                                    .textFieldStyle(.roundedBorder)
                                    .onChange(of: state.config.user) { _, _ in state.saveConfig() }
                            }
                            .frame(width: 110)

                            Spacer()
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            let keyExists = FileManager.default.fileExists(atPath: (state.config.keyPath as NSString).expandingTildeInPath)
                            HStack {
                                Text(state.tr("SSH 私钥文件", "SSH Private Key"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Label(
                                    keyExists ? state.tr("文件存在", "Key found") : state.tr("文件不存在", "Missing"),
                                    systemImage: keyExists ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                                )
                                .font(.caption2)
                                .foregroundStyle(keyExists ? .green : .orange)
                            }
                            HStack(spacing: 8) {
                                TextField("~/.ssh/id_rsa4x", text: $state.config.keyPath)
                                    .textFieldStyle(.roundedBorder)
                                    .font(.system(.caption, design: .monospaced))
                                    .onChange(of: state.config.keyPath) { _, _ in state.saveConfig() }
                                Button(state.tr("浏览...", "Browse...")) {
                                    pickKeyFile()
                                }
                                .controlSize(.small)
                            }
                        }

                        Divider()

                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(state.tr("启动 BerryDock 时自动连接设备", "Auto-connect on launch"))
                                    .font(.callout.weight(.medium))
                                Text(state.tr(
                                    "打开软件时自动尝试通过上方 SSH 配置连接上次的 BB10 设备",
                                    "Automatically connect to the configured BB10 device when BerryDock opens"
                                ))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { state.settings.autoConnectOnLaunch },
                                set: {
                                    state.settings.autoConnectOnLaunch = $0
                                    state.saveSettings()
                                }
                            ))
                            .labelsHidden()
                            .toggleStyle(.switch)
                        }

                        HStack(spacing: 8) {
                            Text(state.tr("文件管理默认起始目录", "Default startup directory"))
                                .font(.callout.weight(.medium))
                            Spacer()
                            TextField("/accounts/1000/shared", text: Binding(
                                get: { state.settings.defaultRemotePath },
                                set: {
                                    state.settings.defaultRemotePath = $0
                                    state.saveSettings()
                                }
                            ))
                            .textFieldStyle(.roundedBorder)
                            .font(.system(.caption, design: .monospaced))
                            .frame(width: 280)
                        }
                    }
                    .padding(8)
                }

                // 3. Terminal & Installer Behavior
                GroupBox(state.tr("终端与安装器偏好", "Terminal & Installer Behavior")) {
                    VStack(spacing: 10) {
                        settingToggleRow(
                            title: state.tr("交互终端默认加载 BerryCore 环境 (bash + env.sh)", "Load BerryCore environment (bash + env.sh) in Terminal"),
                            subtitle: state.tr(
                                "开启后自动加载 BerryCore PATH 并优先启动 bash，同时屏蔽内嵌终端的分页卡死",
                                "Sources BerryCore env.sh and launches bash automatically when available"
                            ),
                            binding: Binding(
                                get: { state.useBerryCoreEnvInConsole },
                                set: {
                                    state.useBerryCoreEnvInConsole = $0
                                    state.saveSettings()
                                }
                            )
                        )
                        Divider()
                        settingToggleRow(
                            title: state.tr("安装 .bar 后自动清理手机临时文件", "Auto-clean temporary .bar after installation"),
                            subtitle: state.tr(
                                "安装成功后自动删除 /var/rootdata 下的临时 .bar 包以节省空间",
                                "Removes temporary uploaded .bar files from /var/rootdata once installed"
                            ),
                            binding: Binding(
                                get: { state.autoCleanupBar },
                                set: {
                                    state.autoCleanupBar = $0
                                    state.saveSettings()
                                }
                            )
                        )
                        Divider()
                        settingToggleRow(
                            title: state.tr("安装 BerryCore 后自动清理 600 MB 临时 zip", "Auto-clean BerryCore temporary zip (~600 MB)"),
                            subtitle: state.tr(
                                "装完自动删除手机 documents 与 berrycore 目录里残留的压缩包",
                                "Deletes temporary berrycore.zip copies on device after installation succeeds"
                            ),
                            binding: Binding(
                                get: { state.autoCleanupBerryCoreZip },
                                set: {
                                    state.autoCleanupBerryCoreZip = $0
                                    state.saveSettings()
                                }
                            )
                        )
                    }
                    .padding(8)
                }

                // 4. Local Folders
                GroupBox(state.tr("本地目录设置", "Local Directories")) {
                    VStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(state.tr("BerryCore 离线包本地目录", "Local BerryCore package folder"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            HStack(spacing: 8) {
                                TextField("", text: Binding(
                                    get: { state.berryCoreFolderPath },
                                    set: {
                                        state.berryCoreFolderPath = $0
                                        state.saveSettings()
                                    }
                                ))
                                .textFieldStyle(.roundedBorder)
                                .font(.system(.caption, design: .monospaced))
                                Button(state.tr("选择...", "Choose...")) {
                                    pickFolder(title: state.tr("选择 BerryCore 目录", "Select BerryCore Folder")) { path in
                                        state.berryCoreFolderPath = path
                                        state.saveSettings()
                                    }
                                }
                                .controlSize(.small)
                            }
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text(state.tr("NVRAM 备份默认保存目录", "Default NVRAM backup folder"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            HStack(spacing: 8) {
                                TextField("", text: Binding(
                                    get: { state.settings.defaultBackupFolder },
                                    set: {
                                        state.settings.defaultBackupFolder = $0
                                        state.saveSettings()
                                    }
                                ))
                                .textFieldStyle(.roundedBorder)
                                .font(.system(.caption, design: .monospaced))
                                Button(state.tr("选择...", "Choose...")) {
                                    pickFolder(title: state.tr("选择默认备份目录", "Select Default Backup Folder")) { path in
                                        state.settings.defaultBackupFolder = path
                                        state.saveSettings()
                                    }
                                }
                                .controlSize(.small)
                            }
                        }
                    }
                    .padding(8)
                }

                // 5. About BerryDock
                GroupBox(state.tr("关于 BerryDock", "About BerryDock")) {
                    HStack(spacing: 16) {
                        if let icon = NSApplication.shared.applicationIconImage {
                            Image(nsImage: icon)
                                .resizable()
                                .frame(width: 58, height: 58)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                Text("BerryDock")
                                    .font(.headline)
                                Text("v\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.1.0")")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(.quaternary, in: Capsule())
                            }
                            Text(state.tr(
                                "面向所有 BlackBerry 10 设备的原生 macOS 桌面工作台（支持 Passport / Classic / Q10 / Q5 / Z30 / Z10 / Leap / Z3 / Porsche Design）",
                                "Native macOS companion workbench for all BlackBerry 10 OS devices (Passport, Classic, Q10, Q5, Z30, Z10, Leap, Z3, Porsche Design)"
                            ))
                            .font(.caption)
                            .foregroundStyle(.secondary)

                            HStack(spacing: 10) {
                                Button(state.tr("在访达中显示应用", "Reveal App in Finder")) {
                                    NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                                }
                                .controlSize(.small)

                                Button(state.tr("恢复默认设置", "Reset Settings"), role: .destructive) {
                                    state.showResetSettingsConfirm = true
                                }
                                .controlSize(.small)
                            }
                            .padding(.top, 4)
                        }
                        Spacer()
                    }
                    .padding(8)
                }
            }
            .padding(20)
        }
        .alert(
            state.tr("确认恢复默认设置？", "Reset All Settings?"),
            isPresented: $state.showResetSettingsConfirm
        ) {
            Button(state.tr("取消", "Cancel"), role: .cancel) {}
            Button(state.tr("确认恢复", "Reset"), role: .destructive) {
                state.resetAllSettings()
            }
        } message: {
            Text(state.tr(
                "这将重置语言、默认目录和连接偏好设置（不会删除手机或电脑上的任何文件）。",
                "This resets language, default paths, and connection preferences. No files on your Mac or device will be deleted."
            ))
        }
    }

    private func settingToggleRow(title: String, subtitle: String, binding: Binding<Bool>) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.callout.weight(.medium))
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("", isOn: binding)
                .labelsHidden()
                .toggleStyle(.switch)
        }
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

    private func pickFolder(title: String, onSelect: (String) -> Void) {
        let panel = NSOpenPanel()
        panel.title = title
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            onSelect(url.path)
        }
    }
}
