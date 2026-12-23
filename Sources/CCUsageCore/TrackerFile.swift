import Foundation

/// The files the app keeps in `~/.claude/cc-usage-tracker`. Its widgets run in
/// their own sandboxed process and read them too.
public enum TrackerFile: String {
    case history = "history.json"
    case latest = "latest.json"

    private func url(in home: URL) -> URL {
        home.appendingPathComponent(".claude/cc-usage-tracker/\(rawValue)")
    }

    public func load<T: Decodable>(_ type: T.Type, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> T? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        guard let data = try? Data(contentsOf: url(in: home)) else { return nil }
        return try? decoder.decode(type, from: data)
    }

    public func save<T: Encodable>(_ value: T) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        try? encoder.encode(value).write(to: url(in: FileManager.default.homeDirectoryForCurrentUser), options: .atomic)
    }
}
