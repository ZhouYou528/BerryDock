<p align="center">
  <img src="assets/icon.png" width="128" height="128" alt="BerryDock Icon" />
</p>

<h1 align="center">BerryDock</h1>

<p align="center">
  <strong>面向所有 BlackBerry 10 设备的原生 macOS 桌面工作台</strong><br/>
  <em>支持 Passport · Classic · Q10 · Q5 · Z30 · Z10 · Leap · Z3 · Porsche Design P'9982/P'9983</em>
</p>

<p align="center">
  <a href="README.md">English README</a> ·
  <a href="CHANGELOG.md">更新日志</a> ·
  <a href="#界面预览">界面预览</a> ·
  <a href="#核心功能">核心功能</a> ·
  <a href="#从源码编译">从源码编译</a> ·
  <a href="#路线图">路线图</a> ·
  <a href="LICENSE">MIT 协议</a>
</p>

---

**BerryDock** 是一款专为现代 macOS（Apple Silicon / Intel，macOS 14+）打造的纯 SwiftUI 原生桌面工具，零第三方依赖、无需 Windows 电脑、无需老旧黑莓 USB 驱动，让你在 Mac 上通过局域网完成绝大部分 BlackBerry 10 的日常管理与命令行操作。

## 界面预览

<p align="center">
  <img src="assets/screenshots/files.png" alt="BerryDock 文件管理" width="100%" />
</p>

<table>
  <tr>
    <td width="50%">
      <strong>应用中心（已安装应用与进程管理）</strong><br/>
      <img src="assets/screenshots/apps.png" alt="BerryDock 应用中心" />
    </td>
    <td width="50%">
      <strong>BerryCore qpkg 图形化软件商店</strong><br/>
      <img src="assets/screenshots/qpkg.png" alt="BerryDock qpkg 商店" />
    </td>
  </tr>
  <tr>
    <td width="50%">
      <strong>交互式 PTY 终端 + 原生终端弹出</strong><br/>
      <img src="assets/screenshots/terminal.png" alt="BerryDock 交互终端" />
    </td>
    <td width="50%">
      <strong>设备状态、NVRAM 备份与 AutoRoot 开关</strong><br/>
      <img src="assets/screenshots/device.png" alt="BerryDock 设备与 Root" />
    </td>
  </tr>
</table>

<p align="center">
  <strong>应用设置与实时中英文双语切换（无需重启）</strong><br/>
  <img src="assets/screenshots/settings-zh.png" alt="BerryDock 中英文双语设置" width="100%" />
</p>

## 核心功能

- **BB10 专属 SSH 引擎与加速**
  - 内置 `Network.framework` 本地回环桥接（`LocalNetworkBridge`），完美适配 macOS 局域网隐私权限。
  - 自动协商 BB10 老版 `OpenSSH 6.2` 兼容加密算法（`diffie-hellman-group14-sha1`、`aes128-ctr`、`hmac-sha1`）与 `ControlMaster` 连接多路复用，点击目录毫秒级响应。
  - 一键 **加速 SSH（关闭 `UseDNS`）**，写入前自动执行 `sshd -t` 校验并优雅重载。
  - 自动读取 `/pps/services/deviceproperties` 与 `/pps/services/hw_info/inventory`，动态识别任意 BB10 机型与系统版本。

- **文件管理 + 在线文本编辑 + Mac 快速预览**
  - 支持全盘目录浏览与常用书签直达（共享目录、下载、文档、照片、BerryCore、NVRAM 备份、`/var/rootdata`、`/`）。
  - 支持从访达拖拽上传、批量下载（带实时速率与取消）、新建目录、重命名与核心 Root 文件删除保护提示。
  - **内置远程文本编辑器（`⌘S` 保存）**：双击或选中手机里的 `.sh`、`.conf`、`.profile`、`sshd_config`、`stop.services` 等文本直接编辑保存回手机。
  - 支持照片/PDF/音视频 **Mac 原生预览** 与 `.zip` **手机端直接解压**。

- **应用中心与进程管理**
  - **已安装应用**：扫描 `/apps/*/META-INF/MANIFEST.MF` 与 `/proc`，实时标识运行状态，支持远程 **启动**、**强制停止**、**直达应用数据目录** 和 **PPS 系统卸载**，自动锁定保护 Root 核心组件（`AppWorld`、`SmartCard`、`Term49` 等）。
  - **手动安装 `.bar` / 插件 / BerryCore**：拖入 `.bar` 通过原生 PPS 队列静默安装并自动清理临时包；支持 AutoRoot `.zip` 插件与 BerryCore 离线一键部署。
  - **实时进程管理**：查看 QNX 实时进程并结束/强杀卡死任务。

- **BerryCore `qpkg` 图形化软件商店**
  - 可视化浏览 [sw7ft/BerryCore](https://github.com/sw7ft/BerryCore) 官方仓库（精选推荐 / 全部仓库 / 已安装扩展 / 内置工具），支持分类筛选、关键词搜索、一键安装/卸载/更新与实时滚动日志。

- **交互式 PTY 终端 + 一键弹出 macOS 原生 Terminal**
  - 窗口内持久 `openpty` + `ssh -tt` 交互会话：保持 `cd` 状态、支持 `↑`/`↓` 历史记录、`Ctrl+C` / `Ctrl+D`、自动加载 BerryCore `bash` + `env.sh`，并内置防分页卡死保护。
  - 右上角一键 **在 macOS 终端打开**，方便使用 `vim`、`nano`、`mc`、`top`、`bcllm` 等全屏终端程序。

- **设备状态与 AutoRoot 管理**
  - 存储空间概览、**NVRAM 基带备份一键拉取到 Mac**、可视化管理 `/var/rootdata/` 开关（`use.root`、`use.sshd`、`use.berrycore`、`backup.nvram`、`run.silent`）、在线编辑 `stop.services` 以及原生 QNX `shutdown -f -S reboot` 一键重启。

- **应用设置与实时中英文双语 UI**
  - 支持 **跟随系统 / 简体中文 / English** 实时无重启切换（支持快捷键 `⌘,` 或顶部快捷按钮）。

## 运行与编译环境

- **Mac**：macOS 14.0+（Apple Silicon 或 Intel），仅需 Xcode Command Line Tools（`xcode-select --install`），无需完整 Xcode 或 Homebrew。
- **手机**：任意已通过 [bb10.root.sx](https://bb10.root.sx/blog) AutoRoot 获取 Root 并开启 `use.sshd` 的 BlackBerry 10 设备（与 Mac 在同一 Wi-Fi）。

## 从源码编译

```bash
git clone https://github.com/ZhouYou528/BerryDock.git
cd BerryDock
chmod +x build.sh
./build.sh
open build/BerryDock.app
```

> 首次打开时请在 macOS 系统弹窗中允许 **本地网络（Local Network）** 权限，以便 BerryDock 访问局域网中的 BlackBerry 10 设备。

## 路线图

- [ ] **未 Root → 已 Root 双模式全生命周期**：未 Root 设备直接通过 Wi-Fi 开发者模式（`https://<IP>:443/cgi-bin/*`）与 SMB 共享即可查看设备信息、侧载签名 `.bar` 和传文件。
- [ ] **可视化 Root 中心**：内置全机型 USB BootROM 硬件检测、可视化 `patch.txt` 配置、固件打包与防呆两步刷机/救砖向导。
- [ ] **独立 `.dmg` 安装包发布**：支持 Apple Silicon / Intel 开箱即用。

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。
