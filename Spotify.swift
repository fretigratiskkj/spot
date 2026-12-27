import SwiftUI
import AuthenticationServices
import CryptoKit

let clientID = "a41360571dbe4a92ace34f3bc09ee727"
private let redirect = "spotfreti://callback"
private let scopes = "user-library-read playlist-read-private user-read-playback-state user-modify-playback-state"

struct Art: Decodable { let url: URL }
struct Artist: Decodable { let name: String }
struct Album: Decodable { let uri: String; let name: String; let images: [Art]?; let artists: [Artist]? }
struct Track: Decodable { let uri: String; let name: String; let duration_ms: Int; let artists: [Artist]; let album: Album? }
struct Playlist: Decodable { let uri: String; let name: String; let images: [Art]? }
struct Page<T: Decodable>: Decodable { let items: [T] }
struct SavedAlbum: Decodable { let album: Album }
struct SavedTrack: Decodable { let track: Track }
struct Playback: Decodable { let is_playing: Bool; let progress_ms: Int?; let item: Track? }
struct Device: Decodable { let id: String?; let type: String }
struct Devices: Decodable { let devices: [Device] }
private struct Token: Decodable { let access_token: String; let expires_in: Double; let refresh_token: String? }

private enum Keychain {
    static let query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrAccount: "spotify-refresh"]
    static func save(_ value: String?) {
        SecItemDelete(query as CFDictionary)
        guard let value else { return }
        var item = query
        item[kSecValueData] = Data(value.utf8)
        SecItemAdd(item as CFDictionary, nil)
    }
    static func load() -> String? {
        var item = query
        item[kSecReturnData] = true
        var out: AnyObject?
        SecItemCopyMatching(item as CFDictionary, &out)
        return (out as? Data).map { String(decoding: $0, as: UTF8.self) }
    }
}

@MainActor @Observable final class Spotify {
    var loggedIn = Keychain.load() != nil
    var albums: [Album] = []
    var playlists: [Playlist] = []
    var liked: [Track] = []
    var now: Playback?
    var message: String?
    private var access = ""
    private var expires = Date.distantPast

    func login(_ session: WebAuthenticationSession) async {
        let verifier = (UUID().uuidString + UUID().uuidString).replacingOccurrences(of: "-", with: "")
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        var c = URLComponents(string: "https://accounts.spotify.com/authorize")!
        c.queryItems = ["client_id": clientID, "response_type": "code", "redirect_uri": redirect,
                        "scope": scopes, "code_challenge_method": "S256", "code_challenge": challenge]
            .map { URLQueryItem(name: $0.key, value: $0.value) }
        do {
            let back = try await session.authenticate(using: c.url!, callbackURLScheme: "spotfreti")
            guard let code = URLComponents(url: back, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "code" })?.value else { throw URLError(.userAuthenticationRequired) }
            try await token(["grant_type": "authorization_code", "code": code,
                             "redirect_uri": redirect, "code_verifier": verifier])
            loggedIn = true
        } catch { message = "Não foi possível entrar. Confira o Client ID e o Redirect URI." }
    }

    private func token(_ fields: [String: String]) async throws {
        var r = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!)
        r.httpMethod = "POST"
        r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var c = URLComponents()
        c.queryItems = fields.merging(["client_id": clientID]) { a, _ in a }
            .map { URLQueryItem(name: $0.key, value: $0.value) }
        r.httpBody = c.percentEncodedQuery?.data(using: .utf8)
        let (data, _) = try await URLSession.shared.data(for: r)
        let t = try JSONDecoder().decode(Token.self, from: data)
        access = t.access_token
        expires = .now + t.expires_in - 60
        if let new = t.refresh_token { Keychain.save(new) }
    }

    func logout() { Keychain.save(nil); access = ""; expires = .distantPast; loggedIn = false }

    @discardableResult
    private func call(_ path: String, method: String = "GET", body: [String: Any]? = nil) async throws -> Data {
        if Date.now > expires {
            guard let refresh = Keychain.load() else { throw URLError(.userAuthenticationRequired) }
            try await token(["grant_type": "refresh_token", "refresh_token": refresh])
        }
        var r = URLRequest(url: URL(string: "https://api.spotify.com/v1/" + path)!)
        r.httpMethod = method
        r.setValue("Bearer \(access)", forHTTPHeaderField: "Authorization")
        if let body { r.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let (data, response) = try await URLSession.shared.data(for: r)
        guard let code = (response as? HTTPURLResponse)?.statusCode, code < 300 else { throw URLError(.badServerResponse) }
        return data
    }

    private func get<T: Decodable>(_ path: String) async throws -> T {
        try JSONDecoder().decode(T.self, from: try await call(path))
    }

    func load() async {
        do {
            let a: Page<SavedAlbum> = try await get("me/albums?limit=30")
            let p: Page<Playlist> = try await get("me/playlists?limit=30")
            let t: Page<SavedTrack> = try await get("me/tracks?limit=50")
            albums = a.items.map(\.album); playlists = p.items; liked = t.items.map(\.track)
            message = nil
        } catch { message = "Não deu para carregar sua biblioteca. Puxe para tentar de novo." }
    }

    func refresh() async {
        guard let data = try? await call("me/player") else { return }
        now = data.isEmpty ? nil : try? JSONDecoder().decode(Playback.self, from: data)
    }

    /// context: álbum ou playlist. tracks: fila avulsa.
    func play(context: String? = nil, tracks: [String]? = nil) async {
        var body: [String: Any] = [:]
        if let context { body["context_uri"] = context }
        if let tracks { body["uris"] = tracks }
        await command("play", method: "PUT", body: body.isEmpty ? nil : body)
    }

    func command(_ name: String, method: String = "POST", body: [String: Any]? = nil) async {
        do {
            let d: Devices = try await get("me/player/devices")
            guard let id = (d.devices.first { $0.type == "Smartphone" } ?? d.devices.first)?.id else {
                message = "Abra o Spotify uma vez, volte aqui e toque de novo."
                await UIApplication.shared.open(URL(string: "spotify:")!)
                return
            }
            try await call("me/player/\(name)?device_id=\(id)", method: method, body: body)
            message = nil
            try? await Task.sleep(for: .milliseconds(500))
            await refresh()
        } catch { message = "O Spotify recusou o comando. Confira se a conta é Premium." }
    }
}
