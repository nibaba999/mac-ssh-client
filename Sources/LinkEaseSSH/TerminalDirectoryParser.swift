import Foundation

enum TerminalDirectoryParser {
    static func promptDirectory(in output: String) -> String? {
        let cleanOutput = removingANSISequences(from: output)
        let pattern = "(?:^|[\\r\\n])[^@\\s\\r\\n]+@[^:\\s\\r\\n]+:(~(?:/[^#$\\r\\n]*)?|/[^#$\\r\\n]*)[#$][ \\t]*"
        guard
            let expression = try? NSRegularExpression(pattern: pattern),
            let match = expression.matches(
                in: cleanOutput,
                range: NSRange(cleanOutput.startIndex..., in: cleanOutput)
            ).last,
            let range = Range(match.range(at: 1), in: cleanOutput)
        else {
            return nil
        }
        return String(cleanOutput[range])
    }

    static func directoryFromOSC7(_ value: String) -> String? {
        if value.hasPrefix("/") {
            return value.removingPercentEncoding ?? value
        }
        guard let url = URL(string: value), url.scheme == "file" else { return nil }
        return url.path.removingPercentEncoding ?? url.path
    }

    private static func removingANSISequences(from value: String) -> String {
        let pattern = "\u{001B}\\[[0-?]*[ -/]*[@-~]"
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return value }
        return expression.stringByReplacingMatches(
            in: value,
            range: NSRange(value.startIndex..., in: value),
            withTemplate: ""
        )
    }
}
