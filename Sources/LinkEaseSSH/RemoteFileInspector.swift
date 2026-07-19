import Foundation

enum RemoteFileInspector {
    static func command(for path: String) -> String {
        let quotedPath = RemoteDirectoryParser.quotedPath(path)
        return """
        target=\(quotedPath)
        LC_ALL=C stat -c 'type=%F\nsize_bytes=%s\npermissions=%A\nowner=%U:%G\nmodified=%y\naccessed=%x\nlinks=%h' -- "$target"
        if [ -d "$target" ]; then
            directory_bytes=$(LC_ALL=C du -sk -- "$target" 2>/dev/null | awk 'NR == 1 { print $1 * 1024 }')
            entry_count=$(LC_ALL=C find "$target" -xdev -printf . 2>/dev/null | wc -c | tr -d ' ')
            printf 'directory_bytes=%s\\n' "${directory_bytes:-0}"
            printf 'entry_count=%s\\n' "${entry_count:-0}"
        fi
        """
    }

    static func parse(_ output: String, path: String) -> RemoteItemProperties? {
        let values = output
            .split(whereSeparator: \.isNewline)
            .reduce(into: [String: String]()) { partialResult, line in
                let pair = line.split(separator: "=", maxSplits: 1)
                guard pair.count == 2 else { return }
                partialResult[String(pair[0])] = String(pair[1])
            }

        guard
            let type = values["type"],
            let permissions = values["permissions"],
            let owner = values["owner"],
            let modified = values["modified"],
            let accessed = values["accessed"],
            let links = values["links"],
            let itemBytes = Int64(values["size_bytes"] ?? "")
        else {
            return nil
        }

        return RemoteItemProperties(
            path: path,
            type: type,
            permissions: permissions,
            owner: owner,
            modified: modified,
            accessed: accessed,
            linkCount: links,
            itemBytes: itemBytes,
            directoryBytes: values["directory_bytes"].flatMap(Int64.init),
            entryCount: values["entry_count"].flatMap(Int.init)
        )
    }
}
