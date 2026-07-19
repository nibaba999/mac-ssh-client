import Testing
@testable import LinkEaseSSH

struct TerminalDirectoryParserTests {
    @Test
    func usesTheMostRecentShellPromptDirectory() {
        let output = "admin@host:~$ cd projects\nadmin@host:~/projects$ "

        #expect(TerminalDirectoryParser.promptDirectory(in: output) == "~/projects")
    }

    @Test
    func acceptsAbsoluteRootPromptAndOSC7URL() {
        let prompt = "\u{001B}[32mroot@host:/srv/app# \u{001B}[0m"

        #expect(TerminalDirectoryParser.promptDirectory(in: prompt) == "/srv/app")
        #expect(TerminalDirectoryParser.directoryFromOSC7("file://host/srv/app%20one") == "/srv/app one")
    }
}
