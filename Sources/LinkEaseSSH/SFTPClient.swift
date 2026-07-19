import Foundation

actor SFTPClient {
    static let shared = SFTPClient()

    func transfer(
        profile: ServerProfile,
        commands: [String],
        password: String?,
        controlPath: String? = nil
    ) -> SSHCommandResult {
        let process = Process()
        let input = Pipe()
        let output = Pipe()
        let error = Pipe()

        process.executableURL = URL(fileURLWithPath: "/usr/bin/sftp")
        process.arguments = SSHLaunchSupport.sftpArguments(for: profile, controlPath: controlPath)
        process.standardInput = input
        process.standardOutput = output
        process.standardError = error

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
            let script = commands.joined(separator: "\n") + "\n"
            try input.fileHandleForWriting.write(contentsOf: Data(script.utf8))
            try input.fileHandleForWriting.close()
            process.waitUntilExit()
        } catch {
            return SSHCommandResult(
                standardOutput: "",
                standardError: "无法启动系统 SFTP：\(error.localizedDescription)",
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
}

enum SFTPCommandBuilder {
    static func quote(_ value: String) -> String {
        "\"\(value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\""))\""
    }
}
