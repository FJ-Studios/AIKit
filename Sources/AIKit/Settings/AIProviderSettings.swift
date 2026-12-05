import Foundation
import TOMLKit

/// The provider list as the operator wrote it: a `[[providers]]` array, in file order.
public struct AIProviderSettings: Sendable, Equatable, Codable {

    /// Key under which the loader puts the settings file's name on the decoder, so a row that fails three levels down
    /// still names the file the operator has to edit.
    public static let fileNameKey = CodingUserInfoKey(rawValue: "AIKit.settingsFileName")!

    /// Every configured provider, IN FILE ORDER.
    public let providers: [AIProviderEntry]

    public init(providers: [AIProviderEntry]) {
        self.providers = providers
    }

    /// Reads a settings document from disk.
    public static func load(from url: URL) throws(AIKitError) -> AIProviderSettings {
        let text: String
        do {
            text = try String(contentsOf: url, encoding: .utf8)
        } catch {
            throw .settings(file: url.path, entry: nil, reason: "it could not be read: \(error.localizedDescription)")
        }
        return try parse(toml: text, file: url.path)
    }

    /// Reads a settings document from TOML text.
    public static func parse(toml: String, file: String) throws(AIKitError) -> AIProviderSettings {
        var decoder = TOMLDecoder()
        decoder.userInfo[fileNameKey] = file
        do {
            let settings = try decoder.decode(AIProviderSettings.self, from: toml)
            try settings.refuseDuplicateIDs(file: file)
            return settings
        } catch let error as AIKitError {
            throw error
        } catch let error as TOMLParseError {
            throw .settings(file: file, entry: nil, reason: "it is not valid TOML: \(error)")
        } catch {
            throw .settings(file: file, entry: nil, reason: "\(error)")
        }
    }

    /// Refuses a document with two rows under one id.
    private func refuseDuplicateIDs(file: String) throws(AIKitError) {
        var seen: Set<AIProviderEntry.EntryID> = []
        for entry in providers {
            guard seen.insert(entry.id).inserted else {
                throw .settings(
                    file: file,
                    entry: entry.id,
                    reason: "two [[providers]] rows carry this id; an id names one provider"
                )
            }
        }
    }

    /// The entry with this id, or nil.
    public func entry(id: AIProviderEntry.EntryID) -> AIProviderEntry? {
        providers.first { $0.id == id }
    }

    /// Every entry of one family, in file order.
    public func entries(family: AIProviderFamily) -> [AIProviderEntry] {
        providers.filter { $0.family == family }
    }
}
