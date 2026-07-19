import Foundation

actor SSHRunner {
    static let shared = SSHRunner()

    func run(
        profile: ServerProfile,
        command: String,
        password: String? = nil,
        controlPath: String? = nil
    ) -> SSHCommandResult {
        let process = Process()
        let output = Pipe()
        let error = Pipe()

        process.executableURL = URL(fileURLWithPath: "/usr/bin/ssh")
        process.standardOutput = output
        process.standardError = error
        process.arguments = SSHLaunchSupport.arguments(
            for: profile,
            command: command,
            controlPath: controlPath
        )

        if profile.authentication == .password {
            guard let environment = SSHLaunchSupport.passwordEnvironment(password) else {
                return SSHCommandResult(
                    standardOutput: "",
                    standardError: "密码认证组件不可用。请重新打包应用后再试。",
                    exitCode: -1
                )
            }
            process.environment = environment
        }

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return SSHCommandResult(
                standardOutput: "",
                standardError: "无法启动系统 SSH：\(error.localizedDescription)",
                exitCode: -1
            )
        }

        let standardOutput = String(
            data: output.fileHandleForReading.readDataToEndOfFile(),
            encoding: .utf8
        ) ?? ""
        let standardError = String(
            data: error.fileHandleForReading.readDataToEndOfFile(),
            encoding: .utf8
        ) ?? ""

        return SSHCommandResult(
            standardOutput: standardOutput,
            standardError: standardError,
            exitCode: process.terminationStatus
        )
    }

    func controlMasterIsActive(profile: ServerProfile, controlPath: String) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ssh")
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        process.arguments = SSHLaunchSupport.controlMasterCheckArguments(
            for: profile,
            controlPath: controlPath
        )

        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }

}

enum SSHLaunchSupport {
    static func arguments(
        for profile: ServerProfile,
        command: String? = nil,
        interactive: Bool = false,
        controlPath: String? = nil
    ) -> [String] {
        var arguments = [
            "-o", "ConnectTimeout=10",
            "-o", "ServerAliveInterval=15",
            "-p", String(profile.port)
        ]

        if interactive {
            arguments.append("-tt")
        }

        if let controlPath {
            arguments += ["-o", "ControlPath=\(controlPath)"]
            if interactive {
                arguments += ["-o", "ControlMaster=yes", "-o", "ControlPersist=no"]
            } else {
                arguments += ["-o", "ControlMaster=no"]
            }
        }

        if let knownHostsURL = knownHostsURL() {
            arguments += [
                "-o", "UserKnownHostsFile=\(knownHostsURL.path)",
                "-o", "StrictHostKeyChecking=accept-new"
            ]
        }

        if profile.authentication == .privateKey, !profile.privateKeyPath.isEmpty {
            arguments += ["-i", profile.privateKeyPath]
        }

        if profile.authentication == .password {
            arguments += [
                "-o", "NumberOfPasswordPrompts=1",
                "-o", "PreferredAuthentications=password,keyboard-interactive"
            ]
        } else {
            arguments += ["-o", "BatchMode=yes"]
        }

        arguments.append(profile.destination)
        if let command {
            arguments.append(command)
        }
        return arguments
    }

    static func controlMasterCheckArguments(for profile: ServerProfile, controlPath: String) -> [String] {
        var arguments = arguments(for: profile, controlPath: controlPath)
        guard let destinationIndex = arguments.lastIndex(of: profile.destination) else {
            return arguments
        }
        arguments.insert(contentsOf: ["-O", "check"], at: destinationIndex)
        return arguments
    }

    static func passwordEnvironment(_ password: String?) -> [String: String]? {
        guard let password, let askPassURL = askPassExecutableURL() else { return nil }

        var environment = ProcessInfo.processInfo.environment
        environment["SSH_ASKPASS"] = askPassURL.path
        environment["SSH_ASKPASS_REQUIRE"] = "force"
        environment["DISPLAY"] = "LinkEaseSSH"
        environment["LINKEASE_SSH_PASSWORD"] = password
        return environment
    }

    static func terminalEnvironment(password: String?) -> [String]? {
        var environment = ProcessInfo.processInfo.environment
        if let password {
            guard let passwordEnvironment = passwordEnvironment(password) else { return nil }
            environment = passwordEnvironment
        }
        environment["TERM"] = "xterm-256color"
        environment["COLORTERM"] = "truecolor"
        return environment.map { "\($0.key)=\($0.value)" }
    }

    static func controlPath(for sessionID: UUID) -> String {
        let cacheDirectory = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Caches/LinkEaseSSH", isDirectory: true)
        try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        let shortID = sessionID.uuidString.replacingOccurrences(of: "-", with: "").prefix(16)
        return cacheDirectory.appendingPathComponent("c-\(shortID)").path
    }

    static func sftpArguments(for profile: ServerProfile, controlPath: String? = nil) -> [String] {
        var arguments = [
            "-b", "-",
            "-o", "ConnectTimeout=15",
            "-P", String(profile.port)
        ]

        if let knownHostsURL = knownHostsURL() {
            arguments += [
                "-o", "UserKnownHostsFile=\(knownHostsURL.path)",
                "-o", "StrictHostKeyChecking=accept-new"
            ]
        }

        if let controlPath {
            arguments += ["-o", "ControlPath=\(controlPath)", "-o", "ControlMaster=no"]
        }

        if profile.authentication == .privateKey, !profile.privateKeyPath.isEmpty {
            arguments += ["-i", profile.privateKeyPath]
        }

        if profile.authentication == .password {
            arguments += [
                "-o", "NumberOfPasswordPrompts=1",
                "-o", "PreferredAuthentications=password,keyboard-interactive"
            ]
        } else {
            arguments += ["-o", "BatchMode=yes"]
        }

        arguments.append(profile.destination)
        return arguments
    }

    private static func askPassExecutableURL() -> URL? {
        let executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
        let candidates = [
            executableURL.deletingLastPathComponent().appendingPathComponent("LinkEaseAskPass"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent("AppBundle/LinkEaseAskPass")
        ]

        return candidates.first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    private static func knownHostsURL() -> URL? {
        guard let applicationSupportURL = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first else {
            return nil
        }

        let directoryURL = applicationSupportURL.appendingPathComponent("LinkEaseSSH", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            return directoryURL.appendingPathComponent("known_hosts")
        } catch {
            return nil
        }
    }
}

enum RemoteDirectoryParser {
    static func parse(_ output: String) -> [RemoteFile] {
        output
            .split(whereSeparator: \.isNewline)
            .compactMap { line in
                let fields = line.split(maxSplits: 8, whereSeparator: \.isWhitespace)
                guard fields.count >= 9, fields[0].count > 0 else { return nil }

                let permissions = String(fields[0])
                let listedName = String(fields[8])
                let name = permissions.first == "l"
                    ? listedName.components(separatedBy: " -> ").first ?? listedName
                    : listedName
                guard name != "." && name != ".." else { return nil }

                let kind: RemoteFile.Kind
                switch permissions.first {
                case "d": kind = .directory
                case "l": kind = .link
                case "-": kind = .file
                default: kind = .other
                }

                let size = fields.count > 4 ? String(fields[4]) : "-"
                let modified = fields.count > 7
                    ? "\(fields[5]) \(fields[6]) \(fields[7])"
                    : "-"

                return RemoteFile(
                    name: name,
                    kind: kind,
                    sizeDescription: size,
                    modifiedDescription: modified,
                    permissions: permissions
                )
            }
            .sorted { lhs, rhs in
                if lhs.kind == .directory && rhs.kind != .directory { return true }
                if lhs.kind != .directory && rhs.kind == .directory { return false }
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
    }

    static func quotedPath(_ path: String) -> String {
        "'\(path.replacingOccurrences(of: "'", with: "'\\\"'\\\"'"))'"
    }
}
