<p align="center">
  <img src="image/icon.png" width="96" alt="LinkEase SSH 图标">
</p>

<h1 align="center">LinkEase SSH</h1>

<p align="center">
  面向交互式 SSH 运维的轻量原生 macOS 工作台。
  <br>
  <a href="README.md">English</a> · <a href="README.zh-CN.md">简体中文</a>
</p>

<p align="center">
  <a href="https://github.com/nibaba999/mac-ssh-client/releases"><img src="https://img.shields.io/github/v/release/nibaba999/mac-ssh-client?display_name=tag&logo=github" alt="最新版本"></a>
  <a href="#系统要求"><img src="https://img.shields.io/badge/平台-macOS%2014%2B-000000?logo=apple" alt="macOS 14+"></a>
  <a href="#从源码构建"><img src="https://img.shields.io/badge/Swift-6.0%2B-F05138?logo=swift" alt="Swift 6+"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/nibaba999/mac-ssh-client" alt="MIT 许可证"></a>
</p>

<p align="center">
  <a href="https://github.com/nibaba999/mac-ssh-client/releases">下载</a> ·
  <a href="#主要功能">功能</a> ·
  <a href="#通过-release-安装">安装</a> ·
  <a href="#数据与安全">安全</a> ·
  <a href="#从源码构建">构建</a>
</p>

---

## 为 SSH 会话而设计

LinkEase SSH 将终端、SFTP 文件管理和系统监控收进同一个原生 macOS 窗口。连接已保存的主机后，可以直接在远程 Shell 中工作；文件浏览器会同步跟随当前目录，系统资源也会持续显示在同一会话内。

## 主要功能

| 工作区 | 能做什么 |
| --- | --- |
| **交互式终端** | 真实 SSH Shell，可直接输入、选择并复制终端文本；另提供长命令编辑发送栏。 |
| **服务器列表** | 保存主机、端口、账号和认证方式；双击已保存服务器即可重连。 |
| **远程文件** | 浏览当前 Shell 所在目录，多选文件后可上传、下载、复制、删除、新建文件或文件夹。 |
| **实时监控** | 查看 CPU、内存、存储、最近一分钟网络速率曲线，以及资源占用最高的远程进程。 |
| **同一会话** | 文件和监控任务复用当前 SSH 连接，避免产生无关的额外会话。 |

## 通过 Release 安装

1. 打开[最新发布页](https://github.com/nibaba999/mac-ssh-client/releases/latest)。
2. 下载 **`LinkEase-SSH-<version>.dmg`**，这是常规 macOS 安装方式。
3. 打开 DMG，将 **LinkEase SSH.app** 拖入 **Applications（应用程序）**。
4. 启动应用，在本机添加第一台服务器即可使用。

ZIP 包内是同一份应用，适合希望手动解压并放置应用的用户。

### macOS 首次启动提示

公开构建使用临时签名，尚未经过 Apple Developer ID 公证。因此 macOS 首次启动时可能显示安全提示。确认文件来自本仓库的 Release 页面后，按住 Control 点击应用，选择 **打开**，再确认一次即可；只需首次操作。

## Releases 是什么

每个 GitHub Release 都对应一个可下载、可追溯的版本：

- **DMG**：带 Applications 快捷方式的 macOS 安装磁盘映像。
- **ZIP**：相同 `.app` 的压缩包，可手动放置。
- **Release Notes**：说明版本范围、安装步骤、已知限制和升级注意事项。

当前 [v1.0.0](https://github.com/nibaba999/mac-ssh-client/releases/tag/v1.0.0) 是首个公开 macOS 版本。发布包绝不会包含你的服务器信息、密码、主机密钥或本地偏好设置。

## 数据与安全

- 本仓库和所有发布包均**不包含**服务器配置、密码、主机密钥或本地偏好设置。
- 服务器资料只保存在当前 macOS 用户的本地偏好数据中。
- 为支持账号密码自动重连，当前版本将密码存入本地偏好数据，而不是 macOS 钥匙串。这不是加密存储；敏感服务器请使用 SSH 私钥，并勿分享本机偏好数据。
- 已接受的 SSH 主机密钥保存在应用的 Application Support 目录，和 `~/.ssh/known_hosts` 相互独立。

## 系统要求

- macOS 14 或更高版本
- Xcode Command Line Tools
- Swift 6

## 从源码构建

```bash
git clone https://github.com/nibaba999/mac-ssh-client.git
cd mac-ssh-client
swift run LinkEaseSSH
```

构建本地应用：

```bash
./scripts/build-app.sh
```

构建本地 DMG 与 ZIP：

```bash
./scripts/build-release.sh
```

生成文件位于 `dist/` 和 `release/`，并且有意不纳入 Git。

## 参与贡献

欢迎提交 Issue 和聚焦的小型 Pull Request。请勿提交账号密码、主机地址、导出的本地偏好数据或构建产物。

## 许可证

本项目使用 [MIT License](LICENSE)。
