import AppKit
import SwiftUI

struct ContentView: View {
    @StateObject private var store = WorkspaceStore()
    @State private var isAddingServer = false
    @State private var editingServer: ServerProfile?

    var body: some View {
        NavigationSplitView {
            ServerSidebar(
                store: store,
                isAddingServer: $isAddingServer,
                editingServer: $editingServer
            )
            .navigationSplitViewColumnWidth(min: 230, ideal: 280, max: 340)
        } detail: {
            if let server = store.selectedServer {
                ServerWorkspace(store: store, server: server)
            } else {
                EmptyWorkspace(store: store, showAddServer: $isAddingServer)
            }
        }
        .frame(minWidth: 900, minHeight: 620)
        .sheet(isPresented: $isAddingServer) {
            ServerEditorSheet { profile, password in
                store.upsert(profile, password: password)
            }
        }
        .sheet(item: $editingServer) { profile in
            ServerEditorSheet(server: profile) { updatedProfile, password in
                store.upsert(updatedProfile, password: password)
            }
        }
    }
}

private struct ServerSidebar: View {
    @ObservedObject var store: WorkspaceStore
    @Binding var isAddingServer: Bool
    @Binding var editingServer: ServerProfile?

    var body: some View {
        VStack(spacing: 0) {
            List(selection: $store.selectedServerID) {
                Section("服务器") {
                    ForEach(store.servers) { server in
                        ServerRow(
                            server: server,
                            isConnected: store.connectedServerIDs.contains(server.id),
                            hasSavedPassword: store.hasSavedPassword(for: server)
                        )
                        .tag(server.id)
                        .onTapGesture(count: 2) {
                            store.connect(server)
                        }
                        .help("双击使用已保存的认证信息连接")
                        .contextMenu {
                            Button("编辑服务器") {
                                editingServer = server
                            }
                            Divider()
                            Button("删除服务器", role: .destructive) {
                                store.remove(server)
                            }
                        }
                    }
                }
            }
            .listStyle(.sidebar)

            if let selectedServer = store.selectedServer,
               store.connectedServerIDs.contains(selectedServer.id) {
                Divider()
                ServerMonitorPanel(
                    store: store,
                    server: selectedServer
                )
            }

            Divider()

            HStack(spacing: 8) {
                Button {
                    isAddingServer = true
                } label: {
                    Label("新建服务器", systemImage: "plus")
                }
                .help("新建服务器")

                if let selectedServer = store.selectedServer {
                    Button {
                        editingServer = selectedServer
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                    .help("编辑当前服务器")
                }

                Spacer()

                Text("\(store.servers.count) 台")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, 12)
            .frame(height: 42)
        }
        .navigationTitle("LinkEase SSH")
    }
}

private struct ServerMonitorPanel: View {
    @ObservedObject var store: WorkspaceStore
    let server: ServerProfile

    private var metrics: ServerMetrics? {
        store.metrics(for: server)
    }

    private var history: [MetricHistorySample] {
        store.metricHistory(for: server)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "chart.xyaxis.line")
                    .foregroundStyle(.teal)
                Text("系统监控")
                    .font(.headline)
                Spacer()
                Text(metrics == nil ? "采集中" : "实时")
                    .font(.caption)
                    .foregroundStyle(metrics == nil ? Color.secondary : Color.green)

                Menu {
                    Picker("进程排序", selection: $store.processSortMode) {
                        ForEach(ProcessSortMode.allCases) { mode in
                            Text("按\(mode.title)占用排序").tag(mode)
                        }
                    }

                    Divider()

                    Picker("显示数量", selection: $store.activeProcessLimit) {
                        Text("显示 3 项").tag(3)
                        Text("显示 5 项").tag(5)
                        Text("显示 8 项").tag(8)
                    }
                } label: {
                    Image(systemName: "slider.horizontal.3")
                }
                .help("设置活跃进程的排序方式和显示数量")
            }

            MonitorUsageRow(
                title: "CPU",
                usage: metrics?.cpuUsage ?? 0,
                detail: metrics.map { "\(percent($0.cpuUsage))" } ?? "--",
                color: .cyan,
                trend: history.map(\.cpuUsage)
            )

            MonitorUsageRow(
                title: "内存",
                usage: metrics?.memoryUsage ?? 0,
                detail: metrics.map { "\(bytes($0.memoryUsedBytes)) / \(bytes($0.memoryTotalBytes))" } ?? "--",
                color: .green,
                trend: history.map(\.memoryUsage)
            )

            MonitorUsageRow(
                title: "存储",
                usage: metrics?.diskUsage ?? 0,
                detail: metrics.map { "\(bytes($0.diskUsedBytes)) / \(bytes($0.diskTotalBytes))" } ?? "--",
                color: .orange,
                trend: history.map(\.diskUsage)
            )

            Divider()

            HStack(spacing: 14) {
                LinkRate(icon: "arrow.down", title: "入", value: metrics?.incomingBytesPerSecond ?? 0, color: .blue)
                LinkRate(icon: "arrow.up", title: "出", value: metrics?.outgoingBytesPerSecond ?? 0, color: .purple)
            }

            NetworkWaveform(
                incoming: history.map(\.incomingBytesPerSecond),
                outgoing: history.map(\.outgoingBytesPerSecond)
            )

            Divider()

            ActiveProcessList(
                processes: metrics?.activeProcesses ?? [],
                sortMode: store.processSortMode,
                limit: store.activeProcessLimit
            )
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func percent(_ value: Double) -> String {
        "\(Int((value * 100).rounded()))%"
    }

    private func bytes(_ value: Double) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(value), countStyle: .binary)
    }
}

private struct ActiveProcessList: View {
    let processes: [RemoteProcess]
    let sortMode: ProcessSortMode
    let limit: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: "cpu")
                    .font(.caption)
                    .foregroundStyle(.pink)
                Text("活跃进程")
                    .font(.caption.weight(.semibold))
                Spacer()
                Text("按\(sortMode.title)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if processes.isEmpty {
                Text("正在采集进程信息")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(processes.prefix(limit)) { process in
                    HStack(spacing: 6) {
                        Text(process.command)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text("\(format(process.cpuPercent))%")
                            .foregroundStyle(.cyan)
                            .frame(width: 36, alignment: .trailing)
                        Text("\(format(process.memoryPercent))%")
                            .foregroundStyle(.green)
                            .frame(width: 36, alignment: .trailing)
                    }
                    .font(.system(size: 10, design: .monospaced))
                    .help("PID \(process.pid)  ·  常驻内存 \(ByteCountFormatter.string(fromByteCount: process.residentBytes, countStyle: .binary))")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("占用系统资源最多的进程")
    }

    private func format(_ value: Double) -> String {
        value < 10 ? String(format: "%.1f", value) : String(format: "%.0f", value)
    }
}

private struct MonitorUsageRow: View {
    let title: String
    let usage: Double
    let detail: String
    let color: Color
    let trend: [Double]

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(detail)
                    .font(.system(.caption, design: .monospaced))
                    .lineLimit(1)
            }

            HStack(spacing: 8) {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.secondary.opacity(0.16))
                        Capsule()
                            .fill(color)
                            .frame(width: max(proxy.size.width * min(max(usage, 0), 1), 4))
                    }
                }
                .frame(height: 5)

                MiniSparkline(values: trend, color: color)
                    .frame(width: 42, height: 16)
            }
        }
    }
}

private struct LinkRate: View {
    let icon: String
    let title: String
    let value: Double
    let color: Color

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(color)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(rate(value))
                .font(.system(.caption, design: .monospaced))
                .lineLimit(1)
        }
    }

    private func rate(_ value: Double) -> String {
        "\(ByteCountFormatter.string(fromByteCount: Int64(value), countStyle: .binary))/s"
    }
}

private struct NetworkWaveform: View {
    let incoming: [Double]
    let outgoing: [Double]

    private var visibleIncoming: [Double] {
        fixedMinuteSamples(incoming)
    }

    private var visibleOutgoing: [Double] {
        fixedMinuteSamples(outgoing)
    }

    private var scaleMaximum: Double {
        NetworkRateScale.ceiling(for: max(visibleIncoming.max() ?? 0, visibleOutgoing.max() ?? 0))
    }

    var body: some View {
        VStack(spacing: 3) {
            HStack(alignment: .top, spacing: 7) {
                NetworkRateAxis(maximum: scaleMaximum)
                    .frame(width: 47, height: 64)

                Canvas { context, size in
                    drawGrid(in: context, size: size)
                    drawWave(visibleIncoming, peak: scaleMaximum, color: .blue, in: context, size: size)
                    drawWave(visibleOutgoing, peak: scaleMaximum, color: .purple, in: context, size: size)
                }
                .frame(height: 64)
            }
            .frame(height: 64)

            HStack {
                Text("60 秒前")
                Spacer()
                Text("30 秒前")
                Spacer()
                Text("现在")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .accessibilityLabel("最近一分钟网络入站和出站速率")
    }

    private func fixedMinuteSamples(_ values: [Double]) -> [Double] {
        let latestValues = Array(values.suffix(MonitoringConfiguration.historySampleCount))
        let missingSamples = max(MonitoringConfiguration.historySampleCount - latestValues.count, 0)
        return Array(repeating: 0, count: missingSamples) + latestValues
    }

    private func drawGrid(in context: GraphicsContext, size: CGSize) {
        let guideColor = Color.secondary.opacity(0.16)
        for fraction in [0.0, 0.25, 0.5, 0.75, 1.0] {
            let y = size.height * fraction
            context.stroke(
                Path { path in
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: size.width, y: y))
                },
                with: .color(guideColor),
                lineWidth: 0.5
            )
        }

        for fraction in [0.0, 0.5, 1.0] {
            let x = size.width * fraction
            context.stroke(
                Path { path in
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: size.height))
                },
                with: .color(guideColor),
                lineWidth: 0.5
            )
        }
    }

    private func drawWave(
        _ values: [Double],
        peak: Double,
        color: Color,
        in context: GraphicsContext,
        size: CGSize
    ) {
        guard values.count > 1 else { return }
        var path = Path()
        for (index, value) in values.enumerated() {
            let x = size.width * CGFloat(index) / CGFloat(max(values.count - 1, 1))
            let y = size.height * (1 - CGFloat(min(max(value / peak, 0), 1)))
            if index == 0 {
                path.move(to: CGPoint(x: x, y: y))
            } else {
                path.addLine(to: CGPoint(x: x, y: y))
            }
        }
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 1.25, lineCap: .round, lineJoin: .round))
    }
}

private struct NetworkRateAxis: View {
    let maximum: Double

    var body: some View {
        VStack(alignment: .trailing) {
            Text(rate(maximum))
            Spacer()
            Text(rate(maximum / 2))
            Spacer()
            Text("0 B/s")
        }
        .font(.system(size: 9, design: .monospaced))
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("网络速率刻度，最高 \(rate(maximum))")
    }

    private func rate(_ value: Double) -> String {
        "\(ByteCountFormatter.string(fromByteCount: Int64(value.rounded()), countStyle: .binary))/s"
    }
}

private enum NetworkRateScale {
    static func ceiling(for peak: Double) -> Double {
        guard peak > 0 else { return 1_024 }

        let magnitude = pow(10, floor(log10(peak)))
        let normalizedPeak = peak / magnitude
        let multiplier: Double
        switch normalizedPeak {
        case ...1:
            multiplier = 1
        case ...2:
            multiplier = 2
        case ...5:
            multiplier = 5
        default:
            multiplier = 10
        }
        return multiplier * magnitude
    }
}

private struct MiniSparkline: View {
    let values: [Double]
    let color: Color

    var body: some View {
        SparklinePath(values: values)
            .stroke(color, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
    }
}

private struct SparklinePath: Shape {
    let values: [Double]

    func path(in rect: CGRect) -> Path {
        guard values.count > 1 else { return Path() }
        var path = Path()

        for (index, value) in values.enumerated() {
            let x = rect.minX + rect.width * CGFloat(index) / CGFloat(values.count - 1)
            let y = rect.maxY - rect.height * CGFloat(min(max(value, 0), 1))
            if index == 0 {
                path.move(to: CGPoint(x: x, y: y))
            } else {
                path.addLine(to: CGPoint(x: x, y: y))
            }
        }
        return path
    }

}

private struct ServerRow: View {
    let server: ServerProfile
    let isConnected: Bool
    let hasSavedPassword: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "server.rack")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(isConnected ? .green : .secondary)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 2) {
                Text(server.name)
                    .lineLimit(1)
                Text("\(server.username)@\(server.host):\(server.port)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            if server.authentication == .password, hasSavedPassword {
                Image(systemName: "key.fill")
                    .font(.caption)
                    .foregroundStyle(.teal)
                    .help("已保存 SSH 密码")
            }

            Circle()
                .fill(isConnected ? Color.green : Color.secondary.opacity(0.38))
                .frame(width: 7, height: 7)
                .accessibilityLabel(isConnected ? "已连接" : "未连接")
        }
        .padding(.vertical, 4)
    }
}

private struct EmptyWorkspace: View {
    @ObservedObject var store: WorkspaceStore
    @Binding var showAddServer: Bool
    @State private var name = ""
    @State private var host = ""
    @State private var port = "22"
    @State private var username = NSUserName()
    @State private var authentication: AuthenticationMode = .sshAgent
    @State private var privateKeyPath = ""
    @State private var password = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("新建连接")
                        .font(.title2.weight(.semibold))
                    Text("填写服务器信息后即可开始测试。")
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    showAddServer = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                }
                .help("打开完整服务器设置")
            }
            .padding(.horizontal, 32)
            .padding(.top, 36)
            .padding(.bottom, 20)

            Form {
                Section("服务器") {
                    TextField("名称", text: $name, prompt: Text("测试服务器"))
                    TextField("主机", text: $host, prompt: Text("IP 地址或域名"))
                    TextField("端口", text: $port)
                    TextField("用户名", text: $username)
                }

                Section("认证") {
                    Picker("认证方式", selection: $authentication) {
                        ForEach(AuthenticationMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }

                    if authentication == .privateKey {
                        HStack(spacing: 8) {
                            TextField("私钥路径", text: $privateKeyPath)
                            Button("选择") {
                                selectPrivateKey()
                            }
                        }
                    } else if authentication == .password {
                        SecureField("密码", text: $password)
                        Text("密码将保存到软件本地配置中。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .formStyle(.grouped)
            .frame(maxWidth: 620)
            .padding(.horizontal, 24)

            HStack {
                Spacer()
                Button("保存并连接") {
                    saveAndConnect()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!isValid)
            }
            .padding(.horizontal, 32)
            .padding(.top, 8)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var isValid: Bool {
        !host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && Int(port).map({ (1...65_535).contains($0) }) == true
            && (authentication != .privateKey || !privateKeyPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            && (authentication != .password || !password.isEmpty)
    }

    private func saveAndConnect() {
        guard let portNumber = Int(port) else { return }
        let trimmedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        let profile = ServerProfile(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? trimmedHost : name.trimmingCharacters(in: .whitespacesAndNewlines),
            host: trimmedHost,
            port: portNumber,
            username: username.trimmingCharacters(in: .whitespacesAndNewlines),
            authentication: authentication,
            privateKeyPath: privateKeyPath.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        store.upsert(profile, password: authentication == .password ? password : nil)
        store.connectSelected()
    }

    private func selectPrivateKey() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.prompt = "选择私钥"

        guard panel.runModal() == .OK, let url = panel.url else { return }
        privateKeyPath = url.path
    }
}

private struct ServerWorkspace: View {
    @ObservedObject var store: WorkspaceStore
    let server: ServerProfile

    var body: some View {
        VSplitView {
            TerminalPanel(store: store, server: server)
                .frame(minHeight: 280)

            RemoteBrowser(store: store, server: server)
                .frame(minHeight: store.isBrowserExpanded ? 180 : 38)
        }
        .navigationTitle(server.name)
    }
}

private struct TerminalPanel: View {
    @ObservedObject var store: WorkspaceStore
    let server: ServerProfile
    @State private var commandDraft = ""
    @State private var isComposerExpanded = false

    private var isConnected: Bool {
        store.connectedServerIDs.contains(server.id)
    }

    private var terminalRequest: TerminalLaunchRequest? {
        store.terminalRequest(for: server)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("命令会话")
                        .font(.headline)
                    Text("\(server.destination)  ·  SSH \(server.port)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                ConnectionBadge(isConnected: isConnected, isConnecting: store.isConnecting)

                if let connectionMessage = store.connectionMessage {
                    Text(connectionMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .frame(maxWidth: 190, alignment: .trailing)
                }

                Button {
                    if isConnected {
                        store.disconnectSelected()
                    } else {
                        store.connectSelected()
                    }
                } label: {
                    Image(systemName: isConnected ? "xmark.circle" : "bolt.horizontal.circle")
                }
                .help(isConnected ? "断开连接" : "连接服务器")
                .disabled(store.isConnecting)

                Button {
                    store.clearTerminal()
                } label: {
                    Image(systemName: "trash")
                }
                .help("清空输出")
                .disabled(terminalRequest == nil)
            }
            .padding(.horizontal, 16)
            .frame(height: 58)

            Divider()

            if let terminalRequest {
                SwiftTermSSHView(
                    request: terminalRequest,
                    clearGeneration: store.terminalClearGeneration,
                    commandRequest: store.terminalCommandRequest,
                    onProcessLaunched: store.terminalProcessLaunched,
                    onProcessTerminated: store.terminalProcessTerminated,
                    onDirectoryChanged: store.terminalDirectoryDidChange
                )
                .id(terminalRequest.id)
            } else {
                ContentUnavailableView {
                    Label("尚未建立会话", systemImage: "terminal")
                } description: {
                    Text("连接后将在这里直接使用远程 Shell。")
                }
            }

            Divider()

            CommandComposer(
                draft: $commandDraft,
                isExpanded: $isComposerExpanded,
                isConnected: isConnected,
                onSend: {
                    store.sendTerminalCommand(commandDraft)
                    commandDraft = ""
                }
            )
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

private struct CommandComposer: View {
    @Binding var draft: String
    @Binding var isExpanded: Bool
    let isConnected: Bool
    let onSend: () -> Void

    private var canSend: Bool {
        isConnected && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextEditor(text: $draft)
                .font(.system(.body, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .frame(height: isExpanded ? 112 : 38)
                .background(Color(nsColor: .textBackgroundColor).opacity(0.55))
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .disabled(!isConnected)
                .overlay(alignment: .topLeading) {
                    if draft.isEmpty {
                        Text("命令编辑器")
                            .font(.system(.body, design: .monospaced))
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .allowsHitTesting(false)
                    }
                }

            Button(action: onSend) {
                Image(systemName: "arrow.up.circle.fill")
            }
            .help("发送编辑器内容到当前 SSH 终端（Command-Return）")
            .keyboardShortcut(.return, modifiers: .command)
            .disabled(!canSend)

            Button {
                isExpanded.toggle()
            } label: {
                Image(systemName: isExpanded ? "chevron.down" : "chevron.up")
            }
            .help(isExpanded ? "收起命令编辑器" : "展开命令编辑器")
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.35))
    }
}

private struct ConnectionBadge: View {
    let isConnected: Bool
    let isConnecting: Bool

    var body: some View {
        HStack(spacing: 6) {
            if isConnecting {
                ProgressView()
                    .controlSize(.small)
                Text("连接中")
            } else {
                Circle()
                    .fill(isConnected ? Color.green : Color.secondary.opacity(0.5))
                    .frame(width: 7, height: 7)
                Text(isConnected ? "已连接" : "未连接")
            }
        }
        .font(.caption)
        .foregroundStyle(isConnected ? Color.green : .secondary)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(isConnected ? Color.green.opacity(0.10) : Color.secondary.opacity(0.08))
        .clipShape(Capsule())
    }
}

private struct RemoteBrowser: View {
    @ObservedObject var store: WorkspaceStore
    let server: ServerProfile
    @State private var prompt: RemoteFilePrompt?
    @State private var pendingDeletion: [RemoteFile]?
    @State private var propertiesTarget: RemoteFile?

    private var isConnected: Bool {
        store.connectedServerIDs.contains(server.id)
    }

    private var selectedFiles: [RemoteFile] {
        store.selectedFiles
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        store.isBrowserExpanded.toggle()
                    }
                } label: {
                    Image(systemName: store.isBrowserExpanded ? "chevron.down" : "chevron.right")
                }
                .help(store.isBrowserExpanded ? "收起目录浏览器" : "展开目录浏览器")

                Image(systemName: "folder")
                    .foregroundStyle(.orange)

                VStack(alignment: .leading, spacing: 1) {
                    Text("远程目录")
                        .font(.headline)
                    Text(isConnected ? store.currentPath : "连接后加载目录")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Button(action: chooseFilesForUpload) {
                    Image(systemName: "arrow.up.doc")
                }
                .help("上传文件或文件夹")
                .disabled(!isConnected || store.isPerformingFileOperation)

                Button {
                    chooseDownloadLocation(for: selectedFiles)
                } label: {
                    Image(systemName: "arrow.down.doc")
                }
                .help("下载选中的文件或文件夹")
                .disabled(!isConnected || selectedFiles.isEmpty || store.isPerformingFileOperation)

                Button {
                    prompt = .copy(selectedFiles)
                } label: {
                    Image(systemName: "doc.on.doc")
                }
                .help("复制选中项目到指定远程路径")
                .disabled(!isConnected || selectedFiles.isEmpty || store.isPerformingFileOperation)

                Button {
                    store.copyRemotePaths(selectedFiles)
                } label: {
                    Image(systemName: "link")
                }
                .help("复制选中项目的远程路径")
                .disabled(!isConnected || selectedFiles.isEmpty)

                Button {
                    showProperties(for: selectedFiles.first)
                } label: {
                    Image(systemName: "info.circle")
                }
                .help("查看选中项目的属性")
                .disabled(!isConnected || selectedFiles.count != 1)

                Button {
                    pendingDeletion = selectedFiles
                } label: {
                    Image(systemName: "trash")
                }
                .help("删除选中的远程项目")
                .disabled(!isConnected || selectedFiles.isEmpty || store.isPerformingFileOperation)

                Divider()
                    .frame(height: 18)

                Button {
                    prompt = .newDirectory
                } label: {
                    Image(systemName: "folder.badge.plus")
                }
                .help("新建文件夹")
                .disabled(!isConnected || store.isPerformingFileOperation)

                Button {
                    prompt = .newFile
                } label: {
                    Image(systemName: "doc.badge.plus")
                }
                .help("新建文件")
                .disabled(!isConnected || store.isPerformingFileOperation)

                Button {
                    store.navigateUp()
                } label: {
                    Image(systemName: "arrow.up")
                }
                .help("上级目录")
                .disabled(!isConnected || store.currentPath == "/")

                Button {
                    store.loadDirectory(path: store.currentPath)
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .help("刷新目录")
                .disabled(!isConnected || store.isLoadingDirectory)

                Spacer()

                if store.isLoadingDirectory || store.isPerformingFileOperation {
                    ProgressView()
                        .controlSize(.small)
                }

                if let fileOperationMessage = store.fileOperationMessage {
                    Text(fileOperationMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .frame(maxWidth: 150, alignment: .trailing)
                }
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, 16)
            .frame(height: 38)

            if store.isBrowserExpanded {
                Divider()

                if isConnected {
                    RemoteFileList(
                        files: store.files,
                        selectedFileIDs: store.selectedFileIDs,
                        onSelect: { file, extending, selectingRange in
                            store.select(file, extending: extending, selectingRange: selectingRange)
                        },
                        onOpen: { store.open($0) },
                        onDownload: { chooseDownloadLocation(for: [$0]) },
                        onCopy: { prompt = .copy([$0]) },
                        onCopyPath: { store.copyRemotePath($0) },
                        onDelete: { pendingDeletion = [$0] },
                        onProperties: showProperties
                    )
                } else {
                    ContentUnavailableView {
                        Label("尚未连接", systemImage: "folder.badge.questionmark")
                    } description: {
                        Text("连接成功后将显示远程目录。")
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.35))
        .sheet(item: $prompt) { prompt in
            RemotePathEditor(prompt: prompt) { value in
                switch prompt {
                case .copy(let files):
                    store.copy(files, to: value)
                case .newFile:
                    store.createItem(named: value, directory: false)
                case .newDirectory:
                    store.createItem(named: value, directory: true)
                }
            }
        }
        .alert(
            "删除 \(pendingDeletion?.count ?? 0) 个项目？",
            isPresented: Binding(
                get: { pendingDeletion != nil },
                set: { if !$0 { pendingDeletion = nil } }
            )
        ) {
            Button("删除", role: .destructive) {
                if let pendingDeletion {
                    store.delete(pendingDeletion)
                }
                pendingDeletion = nil
            }
            Button("取消", role: .cancel) {
                pendingDeletion = nil
            }
        } message: {
            Text("此操作将从远程服务器永久删除所选项目。")
        }
        .sheet(item: $propertiesTarget) { file in
            RemoteFilePropertiesView(file: file, store: store)
        }
    }

    private func chooseFilesForUpload() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = "上传"
        panel.message = "选择要上传到当前远程目录的文件或文件夹"

        guard panel.runModal() == .OK else { return }
        store.upload(localURLs: panel.urls)
    }

    private func chooseDownloadLocation(for files: [RemoteFile]) {
        guard !files.isEmpty else { return }
        if files.count > 1 {
            let panel = NSOpenPanel()
            panel.canChooseFiles = false
            panel.canChooseDirectories = true
            panel.allowsMultipleSelection = false
            panel.prompt = "选择位置"
            panel.message = "选择多个项目的下载位置"

            guard panel.runModal() == .OK, let url = panel.url else { return }
            store.download(files, to: url)
            return
        }

        guard let file = files.first else { return }
        if file.kind == .directory {
            let panel = NSOpenPanel()
            panel.canChooseFiles = false
            panel.canChooseDirectories = true
            panel.allowsMultipleSelection = false
            panel.prompt = "选择位置"
            panel.message = "选择下载文件夹的位置"

            guard panel.runModal() == .OK, let url = panel.url else { return }
            store.download(file, to: url.appendingPathComponent(file.name))
        } else {
            let panel = NSSavePanel()
            panel.nameFieldStringValue = file.name
            panel.prompt = "下载"

            guard panel.runModal() == .OK, let url = panel.url else { return }
            store.download(file, to: url)
        }
    }

    private func showProperties(for file: RemoteFile?) {
        guard let file else { return }
        propertiesTarget = file
        store.loadProperties(for: file)
    }
}

private struct RemoteFileList: View {
    let files: [RemoteFile]
    let selectedFileIDs: Set<RemoteFile.ID>
    let onSelect: (RemoteFile, Bool, Bool) -> Void
    let onOpen: (RemoteFile) -> Void
    let onDownload: (RemoteFile) -> Void
    let onCopy: (RemoteFile) -> Void
    let onCopyPath: (RemoteFile) -> Void
    let onDelete: (RemoteFile) -> Void
    let onProperties: (RemoteFile) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text("名称")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("权限")
                    .frame(width: 112, alignment: .leading)
                Text("大小")
                    .frame(width: 90, alignment: .trailing)
                Text("修改时间")
                    .frame(width: 140, alignment: .leading)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 16)
            .frame(height: 30)

            Divider()

            ScrollView {
                LazyVStack(spacing: 0) {
                    if files.isEmpty {
                        Text("此目录为空")
                            .foregroundStyle(.secondary)
                            .padding(.top, 28)
                    } else {
                        ForEach(files) { file in
                            RemoteFileRow(
                                file: file,
                                isSelected: selectedFileIDs.contains(file.id)
                            )
                                .onTapGesture {
                                    let modifiers = NSEvent.modifierFlags
                                    onSelect(
                                        file,
                                        modifiers.contains(.command),
                                        modifiers.contains(.shift)
                                    )
                                }
                                .onTapGesture(count: 2) {
                                    if file.kind == .directory { onOpen(file) }
                                }
                                .contextMenu {
                                    Button(file.kind == .directory ? "下载文件夹" : "下载文件") {
                                        onDownload(file)
                                    }
                                    Button("复制到...") {
                                        onCopy(file)
                                    }
                                    Button("复制文件地址") {
                                        onCopyPath(file)
                                    }
                                    Button("属性") {
                                        onProperties(file)
                                    }
                                    Divider()
                                    Button("删除", role: .destructive) {
                                        onDelete(file)
                                    }
                                }

                            Divider()
                        }
                    }
                }
            }
        }
    }
}

private enum RemoteFilePrompt: Identifiable {
    case copy([RemoteFile])
    case newFile
    case newDirectory

    var id: String {
        switch self {
        case .copy(let files): return "copy-\(files.map(\.id).sorted().joined(separator: ","))"
        case .newFile: return "new-file"
        case .newDirectory: return "new-directory"
        }
    }

    var title: String {
        switch self {
        case .copy(let files): return files.count == 1 ? "复制远程项目" : "复制 \(files.count) 个远程项目"
        case .newFile: return "新建远程文件"
        case .newDirectory: return "新建远程文件夹"
        }
    }

    var fieldTitle: String {
        switch self {
        case .copy: return "目标绝对路径"
        case .newFile, .newDirectory: return "名称"
        }
    }
}

private struct RemotePathEditor: View {
    let prompt: RemoteFilePrompt
    let onConfirm: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var value = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(prompt.title)
                .font(.headline)
            TextField(prompt.fieldTitle, text: $value)
                .textFieldStyle(.roundedBorder)
                .font(.system(.body, design: .monospaced))

            HStack {
                Button("取消") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button("确认") {
                    onConfirm(value)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 420)
    }
}

private struct RemoteFileRow: View {
    let file: RemoteFile
    let isSelected: Bool
    @State private var isShowingPreview = false
    @State private var hoverTask: Task<Void, Never>?

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: iconName)
                    .foregroundStyle(iconColor)
                    .frame(width: 18)
                Text(file.name)
                    .lineLimit(1)
                    .foregroundStyle(file.kind == .directory ? Color.primary : .primary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(file.permissions)
                .frame(width: 112, alignment: .leading)
            Text(file.sizeDescription)
                .frame(width: 90, alignment: .trailing)
            Text(file.modifiedDescription)
                .frame(width: 140, alignment: .leading)
        }
        .font(.system(.caption, design: .monospaced))
        .padding(.horizontal, 16)
        .frame(height: 32)
        .contentShape(Rectangle())
        .background(isSelected ? Color.accentColor.opacity(0.18) : Color.clear)
        .onHover { isHovering in
            hoverTask?.cancel()
            if isHovering {
                hoverTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 3_000_000_000)
                    guard !Task.isCancelled else { return }
                    isShowingPreview = true
                }
            } else {
                isShowingPreview = false
            }
        }
        .onDisappear {
            hoverTask?.cancel()
        }
        .popover(isPresented: $isShowingPreview, arrowEdge: .trailing) {
            RemoteFileHoverPreview(file: file)
        }
    }

    private var iconName: String {
        switch file.kind {
        case .directory: return "folder.fill"
        case .file: return "doc.text"
        case .link: return "link"
        case .other: return "questionmark.square.dashed"
        }
    }

    private var iconColor: Color {
        switch file.kind {
        case .directory: return .orange
        case .link: return .purple
        case .file, .other: return .secondary
        }
    }
}

private struct RemoteFileHoverPreview: View {
    let file: RemoteFile

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(file.name)
                .font(.headline)
                .lineLimit(1)
            PropertyLine(label: "类型", value: typeName)
            PropertyLine(label: "大小", value: file.sizeDescription)
            PropertyLine(label: "权限", value: file.permissions)
            PropertyLine(label: "修改", value: file.modifiedDescription)
        }
        .padding(14)
        .frame(width: 280, alignment: .leading)
    }

    private var typeName: String {
        switch file.kind {
        case .directory: return "文件夹"
        case .file: return "文件"
        case .link: return "链接"
        case .other: return "其他"
        }
    }
}

private struct RemoteFilePropertiesView: View {
    let file: RemoteFile
    @ObservedObject var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Image(systemName: iconName)
                    .foregroundStyle(file.kind == .directory ? Color.orange : .accentColor)
                Text(file.name)
                    .font(.headline)
                    .lineLimit(1)
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                }
                .help("关闭属性")
            }

            if store.isLoadingFileProperties {
                HStack(spacing: 10) {
                    ProgressView()
                    Text(file.kind == .directory ? "正在统计文件夹大小和项目数量" : "正在读取文件属性")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 180, alignment: .center)
            } else if let properties = store.fileProperties, properties.path == expectedPath {
                VStack(alignment: .leading, spacing: 9) {
                    PropertyLine(label: "类型", value: properties.type)
                    PropertyLine(label: "占用空间", value: bytes(properties.occupiedBytes))
                    if let entryCount = properties.entryCount {
                        PropertyLine(label: "包含项目", value: "\(entryCount) 项")
                    }
                    PropertyLine(label: "权限", value: properties.permissions)
                    PropertyLine(label: "所有者", value: properties.owner)
                    PropertyLine(label: "修改时间", value: properties.modified)
                    PropertyLine(label: "访问时间", value: properties.accessed)
                    PropertyLine(label: "硬链接", value: properties.linkCount)
                    PropertyLine(label: "路径", value: properties.path)
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                    Text(store.filePropertiesError ?? "暂时无法读取属性")
                        .foregroundStyle(.secondary)
                    Button("重试") {
                        store.loadProperties(for: file)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 180, alignment: .center)
            }
        }
        .padding(20)
        .frame(width: 460, alignment: .leading)
    }

    private var expectedPath: String {
        store.currentPath == "/" ? "/\(file.name)" : "\(store.currentPath)/\(file.name)"
    }

    private var iconName: String {
        switch file.kind {
        case .directory: return "folder.fill"
        case .file: return "doc.text"
        case .link: return "link"
        case .other: return "questionmark.square.dashed"
        }
    }

    private func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .binary)
    }
}

private struct PropertyLine: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .foregroundStyle(.secondary)
                .frame(width: 58, alignment: .trailing)
            Text(value)
                .font(.system(.caption, design: .monospaced))
                .textSelection(.enabled)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .font(.caption)
    }
}
