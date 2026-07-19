# LinkEase SSH

LinkEase SSH is a lightweight native macOS SSH workspace built with SwiftUI and SwiftTerm.

## Features

- Saved SSH server profiles with password, SSH agent, and private-key authentication.
- An interactive terminal that accepts input directly in the remote shell.
- A command composer for editing and sending longer commands.
- A remote directory browser that follows the terminal working directory.
- Upload, download, copy, delete, and create file operations through SFTP and SSH.
- Remote CPU, memory, storage, network, and active-process monitoring.

## Requirements

- macOS 14 or later
- Xcode Command Line Tools
- Swift 6

## Run

```bash
swift run LinkEaseSSH
```

Build an application bundle:

```bash
./scripts/build-app.sh
```

Build local DMG and ZIP release artifacts:

```bash
./scripts/build-release.sh
```

The generated artifacts are kept out of Git and written to `dist/` and `release/`.

## Data And Security

No server profiles, passwords, host keys, or local preferences are included in this repository or in generated application archives.

Profiles are stored only in the current macOS user's local preferences. To support password-based reconnects, this version stores passwords in those local preferences rather than the macOS Keychain. This is not encrypted storage; use SSH keys for sensitive systems and do not share the local preference data.

Accepted SSH host keys are stored in the app's application-support directory, separate from `~/.ssh/known_hosts`.

## License

MIT. See [LICENSE](LICENSE).
