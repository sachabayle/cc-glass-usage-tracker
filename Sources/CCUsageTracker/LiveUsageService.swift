import Foundation
import CCUsageCore

/// Asks the locally installed `claude` CLI for the account's current usage, so
/// the menu bar stays live without a terminal session feeding the statusline
/// bridge (the Claude desktop app never runs it). The CLI signs the request
/// itself, so this app never touches the user's credentials. No prompt is sent
/// to a model, so polling uses no tokens.
enum LiveUsageService {
    private static let request =
        #"{"type":"control_request","request_id":"usage","request":{"subtype":"get_usage"}}"# + "\n"

    /// A menu-bar app doesn't inherit the shell's PATH, so look in the usual
    /// install locations.
    private static var cliPath: String? {
        [NSHomeDirectory() + "/.local/bin/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude"]
            .first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    static func fetch() async -> UsageSnapshot? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(returning: run().flatMap { LiveUsage.parse($0) })
            }
        }
    }

    private static func run() -> Data? {
        guard let cliPath else { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: cliPath)
        // No user settings, MCP servers or tools: only the usage lookup.
        process.arguments = ["-p", "--input-format", "stream-json", "--output-format", "stream-json",
                             "--verbose", "--no-session-persistence", "--strict-mcp-config",
                             "--setting-sources", "", "--tools", ""]
        process.environment = ["HOME": NSHomeDirectory(), "USER": NSUserName(),
                               "PATH": "/usr/bin:/bin:/usr/sbin:/sbin"]
        process.currentDirectoryURL = FileManager.default.temporaryDirectory

        let input = Pipe(), output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice

        do {
            // Written before launch, while our own read end is open: a CLI that
            // exits early can't raise SIGPIPE here.
            try input.fileHandleForWriting.write(contentsOf: Data(request.utf8))
            try process.run()
            try input.fileHandleForWriting.close()
        } catch { return nil }

        // Offline, the CLI may hang; don't let that block later polls.
        let timeout = DispatchWorkItem { process.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + 30, execute: timeout)
        let data = try? output.fileHandleForReading.readToEnd()
        process.waitUntilExit()
        timeout.cancel()
        return data
    }
}
