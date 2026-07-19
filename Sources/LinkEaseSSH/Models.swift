import Foundation

enum AuthenticationMode: String, CaseIterable, Codable, Identifiable {
    case sshAgent
    case privateKey
    case password

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sshAgent:
            return "系统 SSH / Agent"
        case .privateKey:
            return "私钥文件"
        case .password:
            return "账号密码（本地保存）"
        }
    }
}

struct ServerProfile: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var host: String
    var port: Int
    var username: String
    var authentication: AuthenticationMode
    var privateKeyPath: String
    var note: String
    var password: String

    init(
        id: UUID = UUID(),
        name: String,
        host: String,
        port: Int = 22,
        username: String,
        authentication: AuthenticationMode = .sshAgent,
        privateKeyPath: String = "",
        note: String = "",
        password: String = ""
    ) {
        self.id = id
        self.name = name
        self.host = host
        self.port = port
        self.username = username
        self.authentication = authentication
        self.privateKeyPath = privateKeyPath
        self.note = note
        self.password = password
    }

    var destination: String {
        "\(username)@\(host)"
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, host, port, username, authentication, privateKeyPath, note, password
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        host = try values.decode(String.self, forKey: .host)
        port = try values.decode(Int.self, forKey: .port)
        username = try values.decode(String.self, forKey: .username)
        authentication = try values.decode(AuthenticationMode.self, forKey: .authentication)
        privateKeyPath = try values.decodeIfPresent(String.self, forKey: .privateKeyPath) ?? ""
        note = try values.decodeIfPresent(String.self, forKey: .note) ?? ""
        password = try values.decodeIfPresent(String.self, forKey: .password) ?? ""
    }
}

struct TerminalLaunchRequest: Identifiable, Equatable {
    let id: UUID
    let server: ServerProfile
    let password: String?
    let controlPath: String
}

struct TerminalCommandRequest: Identifiable, Equatable {
    let id = UUID()
    let command: String
}

enum ProcessSortMode: String, CaseIterable, Identifiable {
    case cpu
    case memory

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cpu: return "CPU"
        case .memory: return "内存"
        }
    }

    var processSortArgument: String {
        switch self {
        case .cpu: return "-%cpu"
        case .memory: return "-%mem"
        }
    }
}

struct RemoteProcess: Identifiable, Equatable {
    let pid: String
    let command: String
    let cpuPercent: Double
    let memoryPercent: Double
    let residentBytes: Int64

    var id: String { pid }
}

struct RemoteItemProperties: Equatable {
    let path: String
    let type: String
    let permissions: String
    let owner: String
    let modified: String
    let accessed: String
    let linkCount: String
    let itemBytes: Int64
    let directoryBytes: Int64?
    let entryCount: Int?

    var occupiedBytes: Int64 {
        directoryBytes ?? itemBytes
    }
}

struct RemoteFile: Identifiable, Hashable {
    enum Kind: Hashable {
        case directory
        case file
        case link
        case other
    }

    let name: String
    let kind: Kind
    let sizeDescription: String
    let modifiedDescription: String
    let permissions: String

    var id: String { "\(kind)-\(name)-\(modifiedDescription)" }
}

struct SSHCommandResult: Sendable {
    let standardOutput: String
    let standardError: String
    let exitCode: Int32

    var succeeded: Bool { exitCode == 0 }
}
