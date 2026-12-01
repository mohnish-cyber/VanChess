import Foundation

public struct OnlineConfig: Hashable, Sendable {
    public let url: URL
    public let anonKey: String

    public init(url: URL, anonKey: String) {
        self.url = url
        self.anonKey = anonKey
    }

    /// Reads `SupabaseConfig.plist` from `bundle` (`SUPABASE_URL`, `SUPABASE_ANON_KEY`).
    /// Returns `nil` if the file is missing, keys are empty/placeholders, or the URL is invalid.
    public static func load(from bundle: Bundle) -> OnlineConfig? {
        guard let plistURL = bundle.url(forResource: "SupabaseConfig", withExtension: "plist"),
              let data = try? Data(contentsOf: plistURL),
              let raw = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let dict = raw as? [String: Any]
        else {
            return nil
        }

        let rawURL = (dict["SUPABASE_URL"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let rawKey = (dict["SUPABASE_ANON_KEY"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        guard !rawURL.isEmpty,
              !rawKey.isEmpty,
              !rawURL.contains("$("),
              !rawKey.contains("$("),
              let parsedURL = URL(string: rawURL),
              let scheme = parsedURL.scheme?.lowercased(),
              (scheme == "https" || scheme == "http"),
              parsedURL.host != nil
        else {
            return nil
        }

        return OnlineConfig(url: parsedURL, anonKey: rawKey)
    }
}
