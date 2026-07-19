import Testing
@testable import LinkEaseSSH

struct RemoteDirectoryParserTests {
    @Test
    func parsesAndSortsDirectoriesBeforeFiles() {
        let output = """
        drwxr-xr-x  3 root root 4096 Jan 01 12:00 apps
        -rw-r--r--  1 root root  128 Jan 01 12:01 README.md
        lrwxrwxrwx  1 root root   11 Jan 01 12:02 current -> apps
        """

        let files = RemoteDirectoryParser.parse(output)

        #expect(files.map(\.name) == ["apps", "current", "README.md"])
        #expect(files.first?.kind == .directory)
        #expect(files[1].kind == .link)
        #expect(files[2].kind == .file)
    }

    @Test
    func quotesPathsForRemoteShell() {
        #expect(RemoteDirectoryParser.quotedPath("/srv/O'Reilly") == "'/srv/O'\\\"'\\\"'Reilly'")
    }
}
