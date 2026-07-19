import Foundation
import Testing
@testable import LinkEaseSSH

struct ServerProfileTests {
    @Test
    func decodesProfilesSavedBeforeLocalPasswordStorage() throws {
        let id = UUID()
        let legacyData = Data("""
        {
          "id": "\(id.uuidString)",
          "name": "旧服务器",
          "host": "192.0.2.5",
          "port": 22,
          "username": "admin",
          "authentication": "password",
          "privateKeyPath": "",
          "note": ""
        }
        """.utf8)

        let profile = try JSONDecoder().decode(ServerProfile.self, from: legacyData)

        #expect(profile.password.isEmpty)
        #expect(profile.destination == "admin@192.0.2.5")
    }

    @Test
    func encodesPasswordWithTheLocalServerConfiguration() throws {
        let profile = ServerProfile(
            name: "测试服务器",
            host: "192.0.2.8",
            username: "admin",
            authentication: .password,
            password: "local-password"
        )

        let data = try JSONEncoder().encode(profile)
        let decoded = try JSONDecoder().decode(ServerProfile.self, from: data)

        #expect(decoded.password == "local-password")
    }
}
