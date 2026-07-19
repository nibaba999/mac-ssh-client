import Foundation

enum MonitoringConfiguration {
    static let sampleIntervalNanoseconds: UInt64 = 1_000_000_000
    static let inactiveSampleIntervalNanoseconds: UInt64 = 5_000_000_000
    static let historySampleCount = 60
}

struct RemoteMetricsSnapshot: Sendable, Equatable {
    let cpuTotal: Double
    let cpuIdle: Double
    let memoryTotalBytes: Double
    let memoryAvailableBytes: Double
    let diskTotalBytes: Double
    let diskUsedBytes: Double
    let receivedBytes: Double
    let transmittedBytes: Double
    let activeProcesses: [RemoteProcess]
}

struct ServerMetrics: Equatable {
    let cpuUsage: Double
    let memoryUsedBytes: Double
    let memoryTotalBytes: Double
    let diskUsedBytes: Double
    let diskTotalBytes: Double
    let incomingBytesPerSecond: Double
    let outgoingBytesPerSecond: Double
    let activeProcesses: [RemoteProcess]
    let updatedAt: Date

    var memoryUsage: Double {
        usage(used: memoryUsedBytes, total: memoryTotalBytes)
    }

    var diskUsage: Double {
        usage(used: diskUsedBytes, total: diskTotalBytes)
    }

    private func usage(used: Double, total: Double) -> Double {
        guard total > 0 else { return 0 }
        return min(max(used / total, 0), 1)
    }
}

struct MetricHistorySample: Identifiable, Equatable {
    let id = UUID()
    let cpuUsage: Double
    let memoryUsage: Double
    let diskUsage: Double
    let incomingBytesPerSecond: Double
    let outgoingBytesPerSecond: Double
}

enum RemoteMetricsParser {
    static func command(processSort: ProcessSortMode, processLimit: Int) -> String {
        let limit = min(max(processLimit, 1), 10)
        return """
        LC_ALL=C awk '/^cpu / { total = 0; for (i = 2; i <= NF; i++) total += $i; print "cpu_total=" total; print "cpu_idle=" $5 }' /proc/stat
        LC_ALL=C awk '/MemTotal:/ { total = $2 } /MemAvailable:/ { available = $2 } END { print "memory_total=" total; print "memory_available=" available }' /proc/meminfo
        LC_ALL=C df -Pk / | awk 'NR == 2 { print "disk_total=" $2; print "disk_used=" $3 }'
        LC_ALL=C awk -F: 'NR > 2 { iface = $1; gsub(/^[ \\t]+|[ \\t]+$/, "", iface); if (iface != "lo") { values = $2; gsub(/^[ \\t]+/, "", values); split(values, fields, /[ \\t]+/); received += fields[1]; transmitted += fields[9] } } END { print "network_received=" received; print "network_transmitted=" transmitted }' /proc/net/dev
        LC_ALL=C ps -eo pid=,comm=,%cpu=,%mem=,rss= --sort=\(processSort.processSortArgument) | head -n \(limit) | awk 'NF >= 5 { print "process=" $1 "\\t" $2 "\\t" $3 "\\t" $4 "\\t" $5 }'
        """
    }

    static func parse(_ output: String) -> RemoteMetricsSnapshot? {
        var processes: [RemoteProcess] = []
        let values = output
            .split(whereSeparator: \.isNewline)
            .reduce(into: [String: Double]()) { partialResult, line in
                if line.starts(with: "process=") {
                    if let process = parseProcess(String(line.dropFirst("process=".count))) {
                        processes.append(process)
                    }
                    return
                }
                let pair = line.split(separator: "=", maxSplits: 1)
                guard pair.count == 2, let value = Double(pair[1]) else { return }
                partialResult[String(pair[0])] = value
            }

        guard
            let cpuTotal = values["cpu_total"],
            let cpuIdle = values["cpu_idle"],
            let memoryTotal = values["memory_total"],
            let memoryAvailable = values["memory_available"],
            let diskTotal = values["disk_total"],
            let diskUsed = values["disk_used"],
            let received = values["network_received"],
            let transmitted = values["network_transmitted"]
        else {
            return nil
        }

        return RemoteMetricsSnapshot(
            cpuTotal: cpuTotal,
            cpuIdle: cpuIdle,
            memoryTotalBytes: memoryTotal * 1_024,
            memoryAvailableBytes: memoryAvailable * 1_024,
            diskTotalBytes: diskTotal * 1_024,
            diskUsedBytes: diskUsed * 1_024,
            receivedBytes: received,
            transmittedBytes: transmitted,
            activeProcesses: processes
        )
    }

    private static func parseProcess(_ value: String) -> RemoteProcess? {
        let fields = value.split(separator: "\t", omittingEmptySubsequences: false)
        guard
            fields.count == 5,
            let cpuPercent = Double(fields[2]),
            let memoryPercent = Double(fields[3]),
            let residentKilobytes = Int64(fields[4])
        else {
            return nil
        }

        return RemoteProcess(
            pid: String(fields[0]),
            command: String(fields[1]),
            cpuPercent: cpuPercent,
            memoryPercent: memoryPercent,
            residentBytes: residentKilobytes * 1_024
        )
    }
}
