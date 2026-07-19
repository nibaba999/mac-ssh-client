import Testing
@testable import LinkEaseSSH

struct SSHLaunchSupportTests {
    private let profile = ServerProfile(
        name: "测试服务器",
        host: "192.0.2.10",
        port: 2222,
        username: "admin",
        authentication: .password
    )

    @Test
    func interactiveTerminalUsesTTYAndControlMaster() {
        let arguments = SSHLaunchSupport.arguments(
            for: profile,
            interactive: true,
            controlPath: "/tmp/linkease-control"
        )

        #expect(arguments.contains("-tt"))
        #expect(arguments.contains("ControlMaster=yes"))
        #expect(arguments.contains("ControlPersist=no"))
        #expect(arguments.contains("ControlPath=/tmp/linkease-control"))
        #expect(arguments.last == profile.destination)
        #expect(!arguments.joined(separator: " ").contains("LINKEASE_CONNECTED"))
    }

    @Test
    func backgroundCommandsReuseTheTerminalControlPath() {
        let arguments = SSHLaunchSupport.arguments(
            for: profile,
            command: "uname -a",
            controlPath: "/tmp/linkease-control"
        )
        let checkArguments = SSHLaunchSupport.controlMasterCheckArguments(
            for: profile,
            controlPath: "/tmp/linkease-control"
        )

        #expect(arguments.contains("ControlMaster=no"))
        #expect(arguments.contains("ControlPath=/tmp/linkease-control"))
        #expect(arguments.last == "uname -a")
        #expect(checkArguments.contains("-O"))
        #expect(checkArguments.contains("check"))
        #expect(checkArguments.last == profile.destination)
    }
}
