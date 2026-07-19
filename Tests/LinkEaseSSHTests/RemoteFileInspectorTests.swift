import Testing
@testable import LinkEaseSSH

struct RemoteFileInspectorTests {
    @Test
    func parsesDirectoryPropertiesAndAggregateUsage() {
        let output = """
        type=directory
        size_bytes=4096
        permissions=drwxr-xr-x
        owner=admin:staff
        modified=2026-07-18 10:00:00 +0800
        accessed=2026-07-18 10:01:00 +0800
        links=2
        directory_bytes=1048576
        entry_count=42
        """

        let properties = RemoteFileInspector.parse(output, path: "/srv/app")

        #expect(properties?.occupiedBytes == 1_048_576)
        #expect(properties?.entryCount == 42)
        #expect(properties?.owner == "admin:staff")
    }
}
