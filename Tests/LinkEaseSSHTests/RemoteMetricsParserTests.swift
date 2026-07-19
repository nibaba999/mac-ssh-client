import Testing
@testable import LinkEaseSSH

struct RemoteMetricsParserTests {
    @Test
    func parsesLinuxMetricSnapshot() {
        let output = """
        cpu_total=1000
        cpu_idle=400
        memory_total=8192
        memory_available=3072
        disk_total=2097152
        disk_used=1048576
        network_received=1234567
        network_transmitted=7654321
        process=123\tsshd\t12.5\t3.4\t4096
        """

        let snapshot = RemoteMetricsParser.parse(output)

        #expect(snapshot?.cpuTotal == 1000)
        #expect(snapshot?.cpuIdle == 400)
        #expect(snapshot?.memoryTotalBytes == 8_388_608)
        #expect(snapshot?.memoryAvailableBytes == 3_145_728)
        #expect(snapshot?.diskUsedBytes == 1_073_741_824)
        #expect(snapshot?.receivedBytes == 1_234_567)
        #expect(snapshot?.transmittedBytes == 7_654_321)
        #expect(snapshot?.activeProcesses == [
            RemoteProcess(
                pid: "123",
                command: "sshd",
                cpuPercent: 12.5,
                memoryPercent: 3.4,
                residentBytes: 4_194_304
            )
        ])
    }

    @Test
    func rejectsIncompleteMetricOutput() {
        #expect(RemoteMetricsParser.parse("cpu_total=100\n") == nil)
    }
}
