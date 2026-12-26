import Foundation
import Security

/// Spotify oturumu. Anahtarlar iPhone'un Anahtar Zinciri'nde durur, başka yere gönderilmez.
@MainActor
final class Auth {
    static let shared = Auth()
    struct Failure: Error { let status: Int }
    private struct Saved: Codable { var cid, access, refresh: String; var expires: Double }
    private struct Reply: Decodable { let access_token: String; let expires_in: Double; let refresh_token: String? }

    private var saved: Saved?
    private var pending: Task<String, Error>?
    var ready: Bool { saved != nil }
    var expires: Double { saved?.expires ?? 0 }

    private var query: [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "tini.spotify", kSecAttrAccount as String: "session"] }

    private init() {
        var item: CFTypeRef?
        let q = query.merging([kSecReturnData as String: true]) { a, _ in a }
        if SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess, let data = item as? Data { saved = try? JSONDecoder().decode(Saved.self, from: data) }
    }

    func save(cid: String, access: String, refresh: String, expires: Double) { saved = Saved(cid: cid, access: access, refresh: refresh, expires: expires); persist() }
    func clear() { saved = nil; pending?.cancel(); pending = nil; SecItemDelete(query as CFDictionary) }

    private func persist() {
        guard let saved, let data = try? JSONEncoder().encode(saved) else { return }
        SecItemDelete(query as CFDictionary)
        // Telefon kilitliyken de arka planda okunabilsin
        SecItemAdd(query.merging([kSecValueData as String: data, kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]) { a, _ in a } as CFDictionary, nil)
    }

    func token(force: Bool = false) async throws -> String {
        guard let now = saved else { throw Failure(status: 400) }
        if !force, Date().timeIntervalSince1970 < now.expires { return now.access }
        if let pending { return try await pending.value }
        let task = Task { try await self.renew(now) }
        pending = task
        defer { pending = nil }
        return try await task.value
    }

    private func renew(_ old: Saved) async throws -> String {
        var request = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var allowed = CharacterSet.alphanumerics; allowed.insert(charactersIn: "-._~")
        request.httpBody = ["grant_type": "refresh_token", "client_id": old.cid, "refresh_token": old.refresh]
            .map { "\($0)=\($1.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")" }.joined(separator: "&").data(using: .utf8)
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw Failure(status: status) }
        let reply = try JSONDecoder().decode(Reply.self, from: data)
        guard saved != nil else { throw Failure(status: 400) }
        save(cid: old.cid, access: reply.access_token, refresh: reply.refresh_token ?? old.refresh, expires: Date().timeIntervalSince1970 + reply.expires_in - 60)
        return reply.access_token
    }
}
