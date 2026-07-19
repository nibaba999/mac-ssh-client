<p align="center">
  <img src="image/icon.png" width="96" alt="LinkEase SSH icon">
</p>

<h1 align="center">LinkEase SSH</h1>

<p align="center">
  A focused, native macOS workspace for interactive SSH administration.
  <br>
  <a href="README.md">English</a> · <a href="README.zh-CN.md">简体中文</a>
</p>

<p align="center">
  <a href="https://github.com/nibaba999/mac-ssh-client/releases"><img src="https://img.shields.io/github/v/release/nibaba999/mac-ssh-client?display_name=tag&logo=github" alt="Latest release"></a>
  <a href="#requirements"><img src="https://img.shields.io/badge/platform-macOS%2014%2B-000000?logo=apple" alt="macOS 14+"></a>
  <a href="#build-from-source"><img src="https://img.shields.io/badge/Swift-6.0%2B-F05138?logo=swift" alt="Swift 6+"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/nibaba999/mac-ssh-client" alt="MIT License"></a>
</p>

<p align="center">
  <a href="https://github.com/nibaba999/mac-ssh-client/releases">Download</a> ·
  <a href="#what-you-can-do">Features</a> ·
  <a href="#install-from-a-release">Install</a> ·
  <a href="#data-and-security">Security</a> ·
  <a href="#build-from-source">Build</a>
</p>

---

## Built For The SSH Session

LinkEase SSH keeps the work that normally spills across a terminal, an SFTP client, and a system monitor in one native macOS window. Connect to a saved host, work directly in its shell, keep the file browser in the same directory, and see live resource activity without leaving the session.

## What You Can Do

| Workspace | What it gives you |
| --- | --- |
| **Interactive terminal** | A real SSH shell with direct input, text selection and copy, plus a composer for longer commands. |
| **Server profiles** | Save host, port, account and authentication details; double-click a saved server to reconnect. |
| **Remote files** | Browse the active shell directory, multi-select files, then upload, download, copy, delete, or create items. |
| **Live telemetry** | Review CPU, memory, storage, network throughput history, and the busiest remote processes. |
| **One coherent session** | Background file and monitoring commands reuse the active SSH connection instead of opening unrelated sessions. |

## Install From A Release

1. Open the [latest release](https://github.com/nibaba999/mac-ssh-client/releases/latest).
2. Download **`LinkEase-SSH-<version>.dmg`** for the usual macOS installation flow.
3. Open the DMG and drag **LinkEase SSH.app** to **Applications**.
4. Start the app and add your first server profile locally.

The ZIP contains the same application bundle for people who prefer to unpack it manually.

### First Launch On macOS

The public builds are ad-hoc signed and are **not** Apple Developer ID notarized. macOS may show a first-launch warning. After confirming that the file came from this repository's Release page, Control-click the app, choose **Open**, then confirm once. This is required only on the first launch.

## Releases

Each GitHub Release is a versioned, downloadable build:

- **DMG**: installer-style disk image with an Applications shortcut.
- **ZIP**: the same app bundle in an archive for manual placement.
- **Release notes**: scope, install steps, known limits, and upgrade notes for that version.

The current [v1.0.0 release](https://github.com/nibaba999/mac-ssh-client/releases/tag/v1.0.0) is the first public macOS build. Release archives never include your local server profiles, passwords, host keys, or preferences.

## Data And Security

- This repository and every published archive contain **no** server profiles, passwords, host keys, or local preferences.
- Profiles live only in the current macOS user's local preferences.
- To support password-based reconnects, this version stores passwords in those local preferences rather than the macOS Keychain. That storage is not encrypted; use SSH keys for sensitive systems and do not share your local preference data.
- Accepted SSH host keys are kept in the app's application-support directory, separate from `~/.ssh/known_hosts`.

## Requirements

- macOS 14 or later
- Xcode Command Line Tools
- Swift 6

## Build From Source

```bash
git clone https://github.com/nibaba999/mac-ssh-client.git
cd mac-ssh-client
swift run LinkEaseSSH
```

Build a local app bundle:

```bash
./scripts/build-app.sh
```

Build local DMG and ZIP artifacts:

```bash
./scripts/build-release.sh
```

Generated artifacts live in `dist/` and `release/` and are intentionally excluded from Git.

## Contributing

Issues and focused pull requests are welcome. Please keep credentials, host details, exported preferences, and generated build output out of commits.

## License

Released under the [MIT License](LICENSE).
