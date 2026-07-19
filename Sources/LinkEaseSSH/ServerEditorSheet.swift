import AppKit
import SwiftUI

struct ServerEditorSheet: View {
    private let initialServer: ServerProfile?
    private let onSave: (ServerProfile, String?) -> Void
    private let hasStoredPassword: Bool

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var host: String
    @State private var port: String
    @State private var username: String
    @State private var authentication: AuthenticationMode
    @State private var privateKeyPath: String
    @State private var password: String
    @State private var note: String

    init(server: ServerProfile? = nil, onSave: @escaping (ServerProfile, String?) -> Void) {
        initialServer = server
        self.onSave = onSave
        hasStoredPassword = server.map { !$0.password.isEmpty } ?? false
        _name = State(initialValue: server?.name ?? "")
        _host = State(initialValue: server?.host ?? "")
        _port = State(initialValue: String(server?.port ?? 22))
        _username = State(initialValue: server?.username ?? NSUserName())
        _authentication = State(initialValue: server?.authentication ?? .sshAgent)
        _privateKeyPath = State(initialValue: server?.privateKeyPath ?? "")
        _password = State(initialValue: server?.password ?? "")
        _note = State(initialValue: server?.note ?? "")
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section("服务器") {
                    TextField("名称", text: $name, prompt: Text("例如：生产环境"))
                    TextField("主机", text: $host, prompt: Text("example.com 或 192.168.1.10"))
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
                        Text(hasStoredPassword ? "密码已保存在软件本地配置中。" : "新设备的密码会保存在软件本地配置中。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("使用 ssh-agent 或 macOS 钥匙串中已授权的密钥。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("备注") {
                    TextField("可选", text: $note, axis: .vertical)
                        .lineLimit(2...4)
                }
            }
            .formStyle(.grouped)
            .padding(.top, 8)

            Divider()

            HStack {
                Button("取消") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button(initialServer == nil ? "添加服务器" : "保存") {
                    save()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!isValid)
            }
            .padding(16)
        }
        .frame(width: 470, height: authentication == .sshAgent ? 380 : 440)
    }

    private var isValid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && Int(port).map({ (1...65_535).contains($0) }) == true
            && (authentication != .privateKey || !privateKeyPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            && (authentication != .password || hasStoredPassword || !password.isEmpty)
    }

    private func save() {
        guard let portNumber = Int(port) else { return }
        let profile = ServerProfile(
            id: initialServer?.id ?? UUID(),
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            host: host.trimmingCharacters(in: .whitespacesAndNewlines),
            port: portNumber,
            username: username.trimmingCharacters(in: .whitespacesAndNewlines),
            authentication: authentication,
            privateKeyPath: privateKeyPath.trimmingCharacters(in: .whitespacesAndNewlines),
            note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            password: authentication == .password ? password : ""
        )
        onSave(profile, authentication == .password && !password.isEmpty ? password : nil)
        dismiss()
    }

    private func selectPrivateKey() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.prompt = "选择私钥"
        panel.message = "选择用于此服务器的 SSH 私钥文件"

        guard panel.runModal() == .OK, let url = panel.url else { return }
        privateKeyPath = url.path
    }
}
