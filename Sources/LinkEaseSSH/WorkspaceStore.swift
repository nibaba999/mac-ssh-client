import AppKit
import Foundation
import SwiftUI

@MainActor
final class WorkspaceStore: ObservableObject {
    @Published private(set) var servers: [ServerProfile] = []
    @Published var selectedServerID: UUID?
    @Published private(set) var savedPasswordServerIDs: Set<UUID> = []
    @Published private(set) var connectedServerIDs: Set<UUID> = []
    @Published private(set) var terminalLaunch: TerminalLaunchRequest?
    @Published private(set) var terminalClearGeneration = 0
    @Published private(set) var terminalCommandRequest: TerminalCommandRequest?
    @Published private(set) var files: [RemoteFile] = []
    @Published private(set) var selectedFileIDs: Set<RemoteFile.ID> = []
    @Published private(set) var currentPath = "/"
    @Published private(set) var isConnecting = false
    @Published private(set) var connectionMessage: String?
    @Published private(set) var isLoadingDirectory = false
    @Published var isBrowserExpanded = true
    @Published private(set) var metricsByServer: [UUID: ServerMetrics] = [:]
    @Published private(set) var metricHistoryByServer: [UUID: [MetricHistorySample]] = [:]
    @Published private(set) var isPerformingFileOperation = false
    @Published private(set) var fileOperationMessage: String?
    @Published private(set) var fileProperties: RemoteItemProperties?
    @Published private(set) var isLoadingFileProperties = false
    @Published private(set) var filePropertiesError: String?
    @Published var processSortMode: ProcessSortMode = .cpu {
        didSet { UserDefaults.standard.set(processSortMode.rawValue, forKey: processSortDefaultsKey) }
    }
    @Published var activeProcessLimit = 3 {
        didSet { UserDefaults.standard.set(activeProcessLimit, forKey: processLimitDefaultsKey) }
    }

    private let defaultsKey = "linkease-ssh.servers.v1"
    private let legacyKeychainMigrationDefaultsKey = "linkease-ssh.keychain-migration.v1"
    private let processSortDefaultsKey = "linkease-ssh.monitor.process-sort.v1"
    private let processLimitDefaultsKey = "linkease-ssh.monitor.process-limit.v1"
    private var connectionTask: Task<Void, Never>?
    private var previousMetricSnapshots: [UUID: (snapshot: RemoteMetricsSnapshot, date: Date)] = [:]
    private var monitorTask: Task<Void, Never>?
    private var isMonitoringRequestInFlight = false
    private var remoteHomeDirectories: [UUID: String] = [:]
    private var pendingTerminalDirectories: [UUID: String] = [:]
    private var selectionAnchorID: RemoteFile.ID?

    init() {
        loadServers()
        loadMonitoringPreferences()
    }

    var selectedServer: ServerProfile? {
        servers.first { $0.id == selectedServerID }
    }

    func terminalRequest(for server: ServerProfile) -> TerminalLaunchRequest? {
        guard terminalLaunch?.server.id == server.id else { return nil }
        return terminalLaunch
    }

    func hasSavedPassword(for server: ServerProfile) -> Bool {
        savedPasswordServerIDs.contains(server.id)
    }

    var selectedFiles: [RemoteFile] {
        files.filter { selectedFileIDs.contains($0.id) }
    }

    func select(_ file: RemoteFile, extending: Bool, selectingRange: Bool) {
        if selectingRange,
           let anchor = selectionAnchorID,
           let startIndex = files.firstIndex(where: { $0.id == anchor }),
           let endIndex = files.firstIndex(of: file) {
            let range = min(startIndex, endIndex)...max(startIndex, endIndex)
            selectedFileIDs.formUnion(files[range].map(\.id))
        } else if extending {
            if selectedFileIDs.contains(file.id) {
                selectedFileIDs.remove(file.id)
            } else {
                selectedFileIDs.insert(file.id)
            }
        } else {
            selectedFileIDs = [file.id]
        }
        selectionAnchorID = file.id
    }

    func clearFileSelection() {
        selectedFileIDs.removeAll()
        selectionAnchorID = nil
    }

    func upsert(_ server: ServerProfile, password: String? = nil) {
        var persistedServer = server
        if persistedServer.authentication == .password {
            if let password, !password.isEmpty {
                persistedServer.password = password
            } else if persistedServer.password.isEmpty,
                      let existingServer = servers.first(where: { $0.id == persistedServer.id }) {
                persistedServer.password = existingServer.password
            }
            if !persistedServer.password.isEmpty {
                savedPasswordServerIDs.insert(persistedServer.id)
            }
        } else {
            persistedServer.password = ""
            savedPasswordServerIDs.remove(persistedServer.id)
        }

        if let index = servers.firstIndex(where: { $0.id == persistedServer.id }) {
            servers[index] = persistedServer
        } else {
            servers.append(persistedServer)
            selectedServerID = persistedServer.id
        }

        servers.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        persistServers()
    }

    func remove(_ server: ServerProfile) {
        if terminalLaunch?.server.id == server.id {
            closeTerminalSession()
        }
        servers.removeAll { $0.id == server.id }
        connectedServerIDs.remove(server.id)
        savedPasswordServerIDs.remove(server.id)
        metricsByServer.removeValue(forKey: server.id)
        metricHistoryByServer.removeValue(forKey: server.id)
        previousMetricSnapshots.removeValue(forKey: server.id)
        remoteHomeDirectories.removeValue(forKey: server.id)
        pendingTerminalDirectories.removeValue(forKey: server.id)
        if selectedServerID == server.id {
            selectedServerID = servers.first?.id
            clearWorkspace()
        }
        persistServers()
    }

    func connectSelected() {
        guard let server = selectedServer else { return }
        connect(server)
    }

    func connect(_ server: ServerProfile) {
        selectedServerID = server.id
        guard !isConnecting else { return }
        if connectedServerIDs.contains(server.id), terminalLaunch?.server.id == server.id {
            return
        }
        guard validatePassword(for: server) else { return }

        closeTerminalSession()
        let requestID = UUID()
        let request = TerminalLaunchRequest(
            id: requestID,
            server: server,
            password: server.authentication == .password ? server.password : nil,
            controlPath: SSHLaunchSupport.controlPath(for: requestID)
        )
        terminalLaunch = request
        isConnecting = true
        connectionMessage = "正在建立 SSH 会话"
        files = []
        selectedFileIDs.removeAll()
        selectionAnchorID = nil
        currentPath = "/"
    }

    func sendTerminalCommand(_ command: String) {
        guard terminalLaunch != nil, !isConnecting else { return }
        guard !command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        terminalCommandRequest = TerminalCommandRequest(
            command: command.replacingOccurrences(of: "\n", with: "\r")
        )
    }

    func disconnectSelected() {
        guard let server = selectedServer, terminalLaunch?.server.id == server.id else { return }
        closeTerminalSession()
        connectionMessage = "SSH 会话已断开"
    }

    func terminalProcessLaunched(_ requestID: UUID) {
        guard let request = terminalLaunch, request.id == requestID else { return }
        awaitControlMaster(for: request)
    }

    func terminalProcessTerminated(_ requestID: UUID, exitCode: Int32?) {
        guard let request = terminalLaunch, request.id == requestID else { return }

        let wasConnecting = isConnecting
        isConnecting = false
        connectedServerIDs.remove(request.server.id)
        files = []
        stopMonitoring()
        connectionTask?.cancel()
        connectionTask = nil
        connectionMessage = wasConnecting
            ? "SSH 会话未能建立，请查看终端输出"
            : "SSH 会话已结束"
        _ = exitCode
    }

    func clearTerminal() {
        terminalClearGeneration += 1
    }

    func terminalDirectoryDidChange(_ reportedDirectory: String) {
        guard let request = terminalLaunch else { return }
        if isLoadingDirectory {
            pendingTerminalDirectories[request.server.id] = reportedDirectory
            return
        }
        guard let directory = resolvedTerminalDirectory(reportedDirectory, for: request.server.id) else {
            pendingTerminalDirectories[request.server.id] = reportedDirectory
            return
        }
        guard directory != currentPath else { return }
        loadDirectory(path: directory)
    }

    func loadDirectory(path: String) {
        guard
            let server = selectedServer,
            connectedServerIDs.contains(server.id),
            let request = terminalRequest(for: server),
            !isLoadingDirectory
        else {
            return
        }
        guard validatePassword(for: server) else { return }
        let password = server.authentication == .password ? server.password : nil

        isLoadingDirectory = true
        let requestedPath = path
        let command = "LC_ALL=C ls -la -- \(RemoteDirectoryParser.quotedPath(requestedPath))"

        Task {
            let result = await SSHRunner.shared.run(
                profile: server,
                command: command,
                password: password,
                controlPath: request.controlPath
            )
            guard selectedServerID == server.id, terminalLaunch?.id == request.id else { return }
            isLoadingDirectory = false

            if result.succeeded {
                currentPath = requestedPath
                files = RemoteDirectoryParser.parse(result.standardOutput)
                selectedFileIDs = selectedFileIDs.intersection(Set(files.map(\.id)))
                selectionAnchorID = selectedFileIDs.first
            } else {
                files = []
                fileOperationMessage = result.standardError.isEmpty ? "无法读取 \(requestedPath)" : "目录读取失败"
            }

            if let pendingDirectory = pendingTerminalDirectories.removeValue(forKey: server.id) {
                terminalDirectoryDidChange(pendingDirectory)
            }
        }
    }

    func open(_ file: RemoteFile) {
        guard file.kind == .directory else { return }
        let separator = currentPath == "/" ? "" : "/"
        requestTerminalDirectoryChange("\(currentPath)\(separator)\(file.name)")
    }

    func navigateUp() {
        guard currentPath != "/" else { return }
        let parent = (currentPath as NSString).deletingLastPathComponent
        requestTerminalDirectoryChange(parent.isEmpty ? "/" : parent)
    }

    func upload(localURLs: [URL]) {
        guard !localURLs.isEmpty, let context = fileOperationContext() else { return }

        let commands = localURLs.map { url -> String in
            let destination = remotePath(named: url.lastPathComponent)
            let verb = url.hasDirectoryPath ? "put -r" : "put -p"
            return "\(verb) \(SFTPCommandBuilder.quote(url.path)) \(SFTPCommandBuilder.quote(destination))"
        }
        performSFTP(commands: commands, context: context, description: "正在上传")
    }

    func download(_ file: RemoteFile, to destination: URL) {
        guard let context = fileOperationContext() else { return }
        let source = remotePath(for: file)
        let verb = file.kind == .directory ? "get -r" : "get -p"
        let command = "\(verb) \(SFTPCommandBuilder.quote(source)) \(SFTPCommandBuilder.quote(destination.path))"
        performSFTP(commands: [command], context: context, description: "正在下载")
    }

    func download(_ files: [RemoteFile], to directory: URL) {
        guard !files.isEmpty, let context = fileOperationContext() else { return }
        let commands = files.map { file -> String in
            let source = remotePath(for: file)
            let destination = directory.appendingPathComponent(file.name).path
            let verb = file.kind == .directory ? "get -r" : "get -p"
            return "\(verb) \(SFTPCommandBuilder.quote(source)) \(SFTPCommandBuilder.quote(destination))"
        }
        performSFTP(commands: commands, context: context, description: "正在下载 \(files.count) 项")
    }

    func copy(_ file: RemoteFile, to destination: String) {
        copy([file], to: destination)
    }

    func copy(_ files: [RemoteFile], to destination: String) {
        let target = destination.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty, !files.isEmpty else { return }
        let commands = files.map { file -> String in
            let source = remotePath(for: file)
            return file.kind == .directory
                ? "cp -R -- \(RemoteDirectoryParser.quotedPath(source)) \(RemoteDirectoryParser.quotedPath(target))"
                : "cp -- \(RemoteDirectoryParser.quotedPath(source)) \(RemoteDirectoryParser.quotedPath(target))"
        }
        performRemoteFileCommand(commands.joined(separator: "\n"), description: "正在复制 \(files.count) 项")
    }

    func delete(_ file: RemoteFile) {
        delete([file])
    }

    func delete(_ files: [RemoteFile]) {
        guard !files.isEmpty else { return }
        let commands = files.map { file -> String in
            let path = remotePath(for: file)
            return file.kind == .directory
                ? "rm -rf -- \(RemoteDirectoryParser.quotedPath(path))"
                : "rm -f -- \(RemoteDirectoryParser.quotedPath(path))"
        }
        performRemoteFileCommand(commands.joined(separator: "\n"), description: "正在删除 \(files.count) 项")
    }

    func createItem(named name: String, directory: Bool) {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty, !trimmedName.contains("/") else {
            fileOperationMessage = "名称不能为空且不能包含路径分隔符"
            return
        }

        let path = remotePath(named: trimmedName)
        let command = directory
            ? "mkdir -- \(RemoteDirectoryParser.quotedPath(path))"
            : "touch -- \(RemoteDirectoryParser.quotedPath(path))"
        performRemoteFileCommand(command, description: directory ? "正在新建文件夹" : "正在新建文件")
    }

    func copyRemotePath(_ file: RemoteFile) {
        copyRemotePaths([file])
    }

    func copyRemotePaths(_ files: [RemoteFile]) {
        guard !files.isEmpty else { return }
        let paths = files.map(remotePath(for:)).joined(separator: "\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(paths, forType: .string)
        fileOperationMessage = files.count == 1 ? "已复制路径：\(paths)" : "已复制 \(files.count) 个路径"
    }

    func loadProperties(for file: RemoteFile) {
        guard let context = fileOperationContext() else { return }
        let path = remotePath(for: file)
        fileProperties = nil
        filePropertiesError = nil
        isLoadingFileProperties = true

        Task {
            let result = await SSHRunner.shared.run(
                profile: context.server,
                command: RemoteFileInspector.command(for: path),
                password: context.password,
                controlPath: context.controlPath
            )
            guard selectedServerID == context.server.id else { return }
            isLoadingFileProperties = false
            if result.succeeded, let properties = RemoteFileInspector.parse(result.standardOutput, path: path) {
                fileProperties = properties
            } else {
                filePropertiesError = result.standardError.isEmpty ? "无法读取属性" : "属性读取失败"
            }
        }
    }

    func metrics(for server: ServerProfile) -> ServerMetrics? {
        metricsByServer[server.id]
    }

    func metricHistory(for server: ServerProfile) -> [MetricHistorySample] {
        metricHistoryByServer[server.id] ?? []
    }

    private func awaitControlMaster(for request: TerminalLaunchRequest) {
        connectionTask?.cancel()
        connectionTask = Task { [weak self] in
            for _ in 0..<80 {
                guard !Task.isCancelled else { return }
                let isReady = await SSHRunner.shared.controlMasterIsActive(
                    profile: request.server,
                    controlPath: request.controlPath
                )
                guard self?.terminalLaunch?.id == request.id else { return }

                if isReady {
                    self?.terminalSessionBecameReady(request)
                    return
                }
                try? await Task.sleep(nanoseconds: 250_000_000)
            }
        }
    }

    private func terminalSessionBecameReady(_ request: TerminalLaunchRequest) {
        guard terminalLaunch?.id == request.id else { return }
        isConnecting = false
        connectionMessage = nil
        connectedServerIDs.insert(request.server.id)
        startMonitoring(for: request)
        loadRemoteHome(for: request)
    }

    private func closeTerminalSession() {
        guard let request = terminalLaunch else { return }
        connectionTask?.cancel()
        connectionTask = nil
        stopMonitoring()
        connectedServerIDs.remove(request.server.id)
        terminalLaunch = nil
        terminalCommandRequest = nil
        isConnecting = false
        files = []
        selectedFileIDs.removeAll()
        selectionAnchorID = nil
        fileProperties = nil
        filePropertiesError = nil
    }

    private func clearWorkspace() {
        files = []
        selectedFileIDs.removeAll()
        selectionAnchorID = nil
        currentPath = "/"
        connectionMessage = nil
    }

    private func loadRemoteHome(for request: TerminalLaunchRequest) {
        Task {
            let result = await SSHRunner.shared.run(
                profile: request.server,
                command: "printf '%s\\n' \"$HOME\"",
                password: request.password,
                controlPath: request.controlPath
            )
            guard terminalLaunch?.id == request.id else { return }
            let homeDirectory = result.standardOutput.trimmingCharacters(in: .whitespacesAndNewlines)
            guard result.succeeded, homeDirectory.hasPrefix("/") else {
                loadDirectory(path: "/")
                return
            }

            remoteHomeDirectories[request.server.id] = homeDirectory
            if let pendingDirectory = pendingTerminalDirectories.removeValue(forKey: request.server.id) {
                terminalDirectoryDidChange(pendingDirectory)
            } else {
                loadDirectory(path: homeDirectory)
            }
        }
    }

    private func requestTerminalDirectoryChange(_ path: String) {
        guard terminalLaunch != nil else {
            loadDirectory(path: path)
            return
        }
        terminalCommandRequest = TerminalCommandRequest(
            command: "cd -- \(RemoteDirectoryParser.quotedPath(path))"
        )
        terminalDirectoryDidChange(path)
    }

    private func resolvedTerminalDirectory(_ directory: String, for serverID: UUID) -> String? {
        if directory.hasPrefix("/") {
            return (directory as NSString).standardizingPath
        }

        guard directory == "~" || directory.hasPrefix("~/"), let homeDirectory = remoteHomeDirectories[serverID] else {
            return nil
        }
        let suffix = directory == "~" ? "" : String(directory.dropFirst())
        return (homeDirectory + suffix as NSString).standardizingPath
    }

    private func fileOperationContext() -> (server: ServerProfile, password: String?, controlPath: String)? {
        guard
            let server = selectedServer,
            connectedServerIDs.contains(server.id),
            let request = terminalRequest(for: server),
            validatePassword(for: server)
        else {
            fileOperationMessage = "请先连接服务器后再操作远程文件"
            return nil
        }
        return (server, server.authentication == .password ? server.password : nil, request.controlPath)
    }

    private func remotePath(for file: RemoteFile) -> String {
        remotePath(named: file.name)
    }

    private func remotePath(named name: String) -> String {
        currentPath == "/" ? "/\(name)" : "\(currentPath)/\(name)"
    }

    private func performRemoteFileCommand(_ command: String, description: String) {
        guard let context = fileOperationContext() else { return }
        isPerformingFileOperation = true
        fileOperationMessage = description
        let operationPath = currentPath

        Task {
            let result = await SSHRunner.shared.run(
                profile: context.server,
                command: command,
                password: context.password,
                controlPath: context.controlPath
            )
            isPerformingFileOperation = false

            guard selectedServerID == context.server.id else { return }
            if result.succeeded {
                fileOperationMessage = "\(description)完成"
                loadDirectory(path: operationPath)
            } else {
                fileOperationMessage = "\(description)失败"
            }
        }
    }

    private func performSFTP(
        commands: [String],
        context: (server: ServerProfile, password: String?, controlPath: String),
        description: String
    ) {
        isPerformingFileOperation = true
        fileOperationMessage = description
        let operationPath = currentPath

        Task {
            let result = await SFTPClient.shared.transfer(
                profile: context.server,
                commands: commands,
                password: context.password,
                controlPath: context.controlPath
            )
            isPerformingFileOperation = false

            guard selectedServerID == context.server.id else { return }
            if result.succeeded {
                fileOperationMessage = "\(description)完成"
                loadDirectory(path: operationPath)
            } else {
                fileOperationMessage = "\(description)失败"
            }
        }
    }

    private func startMonitoring(for request: TerminalLaunchRequest) {
        stopMonitoring()
        monitorTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.requestMetrics(for: request)
                let interval = NSApplication.shared.isActive
                    ? MonitoringConfiguration.sampleIntervalNanoseconds
                    : MonitoringConfiguration.inactiveSampleIntervalNanoseconds
                try? await Task.sleep(nanoseconds: interval)
            }
        }
    }

    private func stopMonitoring() {
        monitorTask?.cancel()
        monitorTask = nil
        isMonitoringRequestInFlight = false
    }

    private func requestMetrics(for request: TerminalLaunchRequest) {
        guard
            terminalLaunch?.id == request.id,
            connectedServerIDs.contains(request.server.id),
            !isMonitoringRequestInFlight
        else {
            return
        }

        isMonitoringRequestInFlight = true
        let processSortMode = processSortMode
        let processLimit = activeProcessLimit
        Task {
            let result = await SSHRunner.shared.run(
                profile: request.server,
                command: RemoteMetricsParser.command(
                    processSort: processSortMode,
                    processLimit: processLimit
                ),
                password: request.password,
                controlPath: request.controlPath
            )
            guard terminalLaunch?.id == request.id else { return }
            isMonitoringRequestInFlight = false
            guard result.succeeded, let snapshot = RemoteMetricsParser.parse(result.standardOutput) else { return }
            record(snapshot: snapshot, for: request.server.id)
        }
    }

    private func record(snapshot: RemoteMetricsSnapshot, for serverID: UUID) {
        let now = Date()
        let previous = previousMetricSnapshots[serverID]
        let cpuUsage: Double
        let incomingRate: Double
        let outgoingRate: Double

        if let previous {
            let totalDelta = snapshot.cpuTotal - previous.snapshot.cpuTotal
            let idleDelta = snapshot.cpuIdle - previous.snapshot.cpuIdle
            cpuUsage = totalDelta > 0 ? min(max(1 - idleDelta / totalDelta, 0), 1) : 0

            let elapsed = max(now.timeIntervalSince(previous.date), 0.001)
            incomingRate = max(snapshot.receivedBytes - previous.snapshot.receivedBytes, 0) / elapsed
            outgoingRate = max(snapshot.transmittedBytes - previous.snapshot.transmittedBytes, 0) / elapsed
        } else {
            cpuUsage = 0
            incomingRate = 0
            outgoingRate = 0
        }

        previousMetricSnapshots[serverID] = (snapshot, now)
        let metrics = ServerMetrics(
            cpuUsage: cpuUsage,
            memoryUsedBytes: max(snapshot.memoryTotalBytes - snapshot.memoryAvailableBytes, 0),
            memoryTotalBytes: snapshot.memoryTotalBytes,
            diskUsedBytes: snapshot.diskUsedBytes,
            diskTotalBytes: snapshot.diskTotalBytes,
            incomingBytesPerSecond: incomingRate,
            outgoingBytesPerSecond: outgoingRate,
            activeProcesses: snapshot.activeProcesses,
            updatedAt: now
        )
        metricsByServer[serverID] = metrics

        var history = metricHistoryByServer[serverID] ?? []
        history.append(
            MetricHistorySample(
                cpuUsage: metrics.cpuUsage,
                memoryUsage: metrics.memoryUsage,
                diskUsage: metrics.diskUsage,
                incomingBytesPerSecond: metrics.incomingBytesPerSecond,
                outgoingBytesPerSecond: metrics.outgoingBytesPerSecond
            )
        )
        metricHistoryByServer[serverID] = Array(history.suffix(MonitoringConfiguration.historySampleCount))
    }

    private func validatePassword(for server: ServerProfile) -> Bool {
        guard server.authentication == .password else { return true }
        if !server.password.isEmpty {
            savedPasswordServerIDs.insert(server.id)
            return true
        }

        connectionMessage = "请编辑 \(server.name)，输入密码后再连接"
        return false
    }

    private func loadServers() {
        guard
            let data = UserDefaults.standard.data(forKey: defaultsKey),
            let storedServers = try? JSONDecoder().decode([ServerProfile].self, from: data)
        else {
            return
        }

        var loadedServers = storedServers
        if !UserDefaults.standard.bool(forKey: legacyKeychainMigrationDefaultsKey) {
            for index in loadedServers.indices where loadedServers[index].authentication == .password && loadedServers[index].password.isEmpty {
                if let password = LegacyKeychainMigration.takePassword(for: loadedServers[index].id) {
                    loadedServers[index].password = password
                }
            }
            UserDefaults.standard.set(true, forKey: legacyKeychainMigrationDefaultsKey)
        }

        servers = loadedServers
        selectedServerID = loadedServers.first?.id
        savedPasswordServerIDs = Set(loadedServers.compactMap { server in
            server.password.isEmpty ? nil : server.id
        })
        if loadedServers != storedServers {
            persistServers()
        }
    }

    private func loadMonitoringPreferences() {
        if let sortRawValue = UserDefaults.standard.string(forKey: processSortDefaultsKey),
           let sortMode = ProcessSortMode(rawValue: sortRawValue) {
            processSortMode = sortMode
        }
        let storedLimit = UserDefaults.standard.integer(forKey: processLimitDefaultsKey)
        if [3, 5, 8].contains(storedLimit) {
            activeProcessLimit = storedLimit
        }
    }

    private func persistServers() {
        guard let data = try? JSONEncoder().encode(servers) else { return }
        UserDefaults.standard.set(data, forKey: defaultsKey)
    }
}
