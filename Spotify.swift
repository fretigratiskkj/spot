import SwiftUI
import AuthenticationServices
import CryptoKit

let clientID = "a41360571dbe4a92ace34f3bc09ee727"
private let redirect = "spotfreti://callback"
private let scopes = "user-read-playback-position user-library-read playlist-read-private user-read-playback-state user-modify-playback-state user-read-recently-played user-top-read user-follow-read playlist-modify-private playlist-modify-public ugc-image-upload user-library-modify user-follow-modify"

struct Art: Codable { let url: URL }
struct Artist: Codable { let name: String; let uri: String? }
struct TopArtist: Codable { let uri: String; let name: String; let images: [Art]? }
struct Me: Codable { let id: String?; let display_name: String?; let images: [Art]? }
struct Found: Decodable { let tracks: Page<Track> }
struct Results: Decodable { let tracks: Page<Track>?; let artists: Page<TopArtist>?; let albums: Page<Album>?; let playlists: Page<Playlist?>? }
struct Album: Codable { let uri: String; let name: String; let images: [Art]?; let artists: [Artist]?; let release_date: String?; let album_type: String?; let total_tracks: Int? }
struct Track: Codable {
    let uri: String; let name: String; let duration_ms: Int; let artists: [Artist]; var album: Album?; let explicit: Bool?
    private enum Keys: String, CodingKey { case uri, name, duration_ms, artists, album, explicit, show }
    /// Episódios não têm artistas nem álbum: o programa ocupa o lugar dos dois.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        uri = try c.decode(String.self, forKey: .uri)
        name = try c.decode(String.self, forKey: .name)
        duration_ms = try c.decode(Int.self, forKey: .duration_ms)
        explicit = try c.decodeIfPresent(Bool.self, forKey: .explicit)
        let show = try c.decodeIfPresent(Album.self, forKey: .show)
        album = (try? c.decode(Album.self, forKey: .album)) ?? show
        artists = try c.decodeIfPresent([Artist].self, forKey: .artists) ?? show.map { [Artist(name: $0.name, uri: nil)] } ?? []
    }
}
struct Show: Decodable { let id: String; let name: String; let publisher: String?; let images: [Art]? }
struct SavedShow: Decodable { let show: Show }
struct Resume: Decodable { let resume_position_ms: Int; let fully_played: Bool }
struct Episode: Decodable { let uri: String; let name: String; let duration_ms: Int; let release_date: String?; let images: [Art]?; let resume_point: Resume? }
struct Owner: Codable { let id: String?; let display_name: String? }
struct Playlist: Codable { let uri: String; let name: String; let images: [Art]?; let owner: Owner? }
struct Following: Decodable { let artists: Page<TopArtist> }
struct Page<T: Decodable>: Decodable { let items: [T]; let total: Int? }
/// O que fica guardado no celular para o app abrir na hora.
private struct Stored: Codable {
    let date: Date; let me: Me?; let albums: [Album]; let playlists: [Playlist]; let liked: [Track]
    let likedDates: [String: String]; let followed: [TopArtist]; let recent: [Track]; let artists: [TopArtist]
}
struct SavedAlbum: Decodable { let album: Album }
struct SavedTrack: Decodable { let track: Track; let added_at: String? }
struct Playback: Decodable { let is_playing: Bool; var progress_ms: Int?; let item: Track?; let shuffle_state: Bool?; let repeat_state: String? }
struct Device: Decodable { let id: String?; let type: String; let name: String; let is_active: Bool }
struct Entry: Decodable { let item: Track?; let track: Track? }
private struct Seen: Decodable { struct Used: Decodable { let id: String? }; let device: Used? }
private struct Queue: Decodable { let queue: [Track] }
private struct Lyrics: Decodable { let syncedLyrics: String?; let lyricsfile: String?; let duration: Double? }
private struct DeezerList: Decodable { let data: [DeezerID] }
private struct DeezerID: Decodable { let id: Int }
private struct DeezerTrack: Decodable { let bpm: Double? }
/// Trecho cantado: quantas letras vêm antes, quantas tem e quando começa e termina.
struct Word: Codable { let offset: Int; let count: Int; let start: Double; let end: Double? }
struct Line: Identifiable, Codable { let id: Int; let time: Double; let text: String; var words: [Word] = [] }
struct Devices: Decodable { let devices: [Device] }
private struct Token: Decodable { let scope: String?; let access_token: String; let expires_in: Double; let refresh_token: String? }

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
    /// Quando cada música foi curtida (data no formato ISO 8601).
    var likedDates: [String: String] = [:]
    /// Lançamentos já buscados, para não repetir dezenas de pedidos.
    var releases: [Album] = []
    var now: Playback?
    var fetched = Date.now
    private var granted = ""
    private var lastError = ""
    private var hold = Date.distantPast
    var me: Me?
    var followed: [TopArtist] = []
    var recent: [Track] = []
    var artists: [TopArtist] = []
    var devices: [Device] = []
    var loadingLiked = false
    var covers: [String: URL] = [:]
    var message: String?
    private var access = ""
    private var expires = Date.distantPast
    private var renewing: Task<Void, Error>?
    /// Fica salvo: fechar o app não faz ele esquecer o bloqueio do Spotify.
    private var blockedUntil = Date(timeIntervalSince1970: UserDefaults.standard.double(forKey: "blockedUntil")) {
        didSet { UserDefaults.standard.set(blockedUntil.timeIntervalSince1970, forKey: "blockedUntil") }
    }
    private var loading = false
    /// Play que não pegou porque o Spotify estava dormindo: é reenviado quando você voltar.
    private var waiting: (body: [String: Any]?, date: Date)?
    private var retrying = false
    private var storedAt = Date.distantPast
    private static let file = URL.applicationSupportDirectory.appending(path: "biblioteca.json")

    init() { restore() }

    private func restore() {
        guard loggedIn, let data = try? Data(contentsOf: Self.file),
              let saved = try? JSONDecoder().decode(Stored.self, from: data) else { return }
        storedAt = saved.date; me = saved.me; albums = saved.albums; playlists = saved.playlists
        liked = saved.liked; likedDates = saved.likedDates; followed = saved.followed
        recent = saved.recent; artists = saved.artists
    }

    private func store(_ date: Date) {
        guard loggedIn else { return }
        storedAt = date
        let saved = Stored(date: date, me: me, albums: albums, playlists: playlists, liked: liked,
                           likedDates: likedDates, followed: followed, recent: recent, artists: artists)
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try? JSONEncoder().encode(saved).write(to: Self.file, options: .atomic)
    }

    func login(_ session: WebAuthenticationSession) async {
        let verifier = (UUID().uuidString + UUID().uuidString).replacingOccurrences(of: "-", with: "")
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        var c = URLComponents(string: "https://accounts.spotify.com/authorize")!
        c.queryItems = ["client_id": clientID, "response_type": "code", "redirect_uri": redirect,
                        "scope": scopes, "code_challenge_method": "S256", "show_dialog": "true", "code_challenge": challenge]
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
        if let scope = t.scope { granted = scope }
        expires = .now + t.expires_in - 60
        if let new = t.refresh_token { Keychain.save(new) }
    }

    func logout() { try? FileManager.default.removeItem(at: Self.file); storedAt = .distantPast; me = nil; albums = []; playlists = []; liked = []; followed = []; recent = []; artists = []; releases = []; likedDates = [:]; Keychain.save(nil); access = ""; expires = .distantPast; loggedIn = false }

    /// Um pedido de token por vez: o Spotify troca o refresh token, e dois pedidos juntos se atrapalham.
    private func renew() async throws {
        if let renewing { return try await renewing.value }
        guard let refresh = Keychain.load() else { throw URLError(.userAuthenticationRequired) }
        let task = Task { try await token(["grant_type": "refresh_token", "refresh_token": refresh]) }
        renewing = task
        defer { renewing = nil }
        try await task.value
    }

    /// Faz o pedido e respeita o limite do Spotify (erro 429): espera o tempo que ele mandar e tenta de novo.
    @discardableResult
    private func call(_ path: String, method: String = "GET", body: [String: Any]? = nil, raw: Data? = nil) async throws -> Data {
        var attempt = 0
        while true {
            let wait = blockedUntil.timeIntervalSinceNow
            if wait > 30 {
                lastError = "429: muitos pedidos. Espere \(Int(wait / 60) + 1) min."
                throw URLError(.badServerResponse)
            }
            if wait > 0 { try await Task.sleep(for: .seconds(wait)) }
            if Date.now > expires { try await renew() }
            let (data, response) = try await send(path, method: method, body: body, raw: raw)
            let code = response?.statusCode ?? 0
            if (200..<300).contains(code) { return data }
            attempt += 1
            if code == 429 {
                let pause = response?.value(forHTTPHeaderField: "Retry-After").flatMap { Double($0) } ?? 3
                blockedUntil = .now + pause
                if attempt < 3 { continue }
            }
            let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let reason = (json?["error"] as? [String: Any])?["message"] as? String
            lastError = "\(code): \(reason ?? String(decoding: data.prefix(160), as: UTF8.self))"
            throw URLError(.badServerResponse)
        }
    }

    private func send(_ path: String, method: String, body: [String: Any]?, raw: Data?) async throws -> (Data, HTTPURLResponse?) {
        var r = URLRequest(url: URL(string: "https://api.spotify.com/v1/" + path)!)
        r.httpMethod = method
        r.setValue("Bearer \(access)", forHTTPHeaderField: "Authorization")
        if let body {
            r.httpBody = try JSONSerialization.data(withJSONObject: body)
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if let raw {
            r.httpBody = raw
            r.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await URLSession.shared.data(for: r)
        return (data, response as? HTTPURLResponse)
    }

    func get<T: Decodable>(_ path: String) async throws -> T {
        try JSONDecoder().decode(T.self, from: try await call(path))
    }

    /// Quanto esperar até a próxima consulta: menos quando a música está acabando.
    var nextPoll: Double {
        guard now?.is_playing == true, let item = now?.item else { return 3 }
        let left = Double(item.duration_ms - (now?.progress_ms ?? 0)) / 1000 - Date.now.timeIntervalSince(fetched)
        return min(3, max(1, left + 0.3))
    }

    /// Um pedido de cada vez, e cada parte é independente: se uma falhar, as outras aparecem.
    /// force: false usa só o que está guardado, se tiver menos de 3 horas.
    func load(force: Bool = true) async {
        if !force, Date.now.timeIntervalSince(storedAt) < 3 * 3600 { return }
        if loading { return }
        loading = true
        defer { loading = false }
        var failure = ""
        func fetch<T: Decodable>(_ path: String) async -> T? {
            do { return try await get(path) }
            catch {
                failure = lastError.isEmpty ? error.localizedDescription : lastError
                return nil
            }
        }
        lastError = ""
        if let profile: Me = await fetch("me") { me = profile }
        if let page: Page<Playlist> = await fetch("me/playlists?limit=50") { playlists = page.items }
        if let page: Page<SavedAlbum> = await fetch("me/albums?limit=50") { albums = page.items.map(\.album) }
        if let page: Page<SavedTrack> = await fetch("me/tracks?limit=50") {
            for saved in page.items { likedDates[saved.track.uri] = saved.added_at }
            // Se o total e as 50 mais novas não mudaram, não baixa tudo de novo.
            let same = page.total == liked.count && liked.prefix(page.items.count).map(\.uri) == page.items.map(\.track.uri)
            if !same {
                if liked.count <= 50 || page.items.count < 50 { liked = page.items.map(\.track) }
                if page.items.count == 50 { Task { await loadAllLiked() } }
            }
        }
        if let following: Following = await fetch("me/following?type=artist&limit=50") { followed = following.artists.items }
        if let page: Page<SavedTrack> = await fetch("me/player/recently-played?limit=30") {
            var seen = Set<String>()
            recent = page.items.map(\.track).filter { seen.insert($0.album?.uri ?? $0.uri).inserted }
        }
        if let page: Page<TopArtist> = await fetch("me/top/artists?limit=20") { artists = page.items }
        message = failure.isEmpty ? nil : "Parte da biblioteca não carregou (\(failure.prefix(90))). Puxe para tentar de novo."
        // Com falha, a data fica antiga para tentar de novo na próxima abertura.
        store(failure.isEmpty ? .now : .distantPast)
    }

    /// A API entrega no máximo 50 por vez, então busca página por página até acabar.
    private func loadAllLiked() async {
        if loadingLiked { return }
        loadingLiked = true
        defer { loadingLiked = false }
        var all: [Track] = []
        var offset = 0
        var failures = 0
        while true {
            do {
                let page: Page<SavedTrack> = try await get("me/tracks?limit=50&offset=\(offset)")
                all += page.items.map(\.track)
                for saved in page.items { likedDates[saved.track.uri] = saved.added_at }
                if all.count > liked.count { liked = all }
                if page.items.count < 50 { break }
                offset += 50
                failures = 0
                try? await Task.sleep(for: .milliseconds(400))
            } catch {
                failures += 1
                if failures > 3 || !loggedIn {
                    message = "Não deu para carregar todas as curtidas. Puxe para tentar de novo."
                    store(.distantPast)
                    return
                }
                try? await Task.sleep(for: .seconds(5))
            }
        }
        liked = all
        store(storedAt)
    }

    func refresh() async {
        if Date.now < hold { return }
        let sent = Date.now
        lastError = ""
        do {
            let data = try await call("me/player?additional_types=episode")
            if Date.now < hold { return }
            fetched = sent + Date.now.timeIntervalSince(sent) / 2
            if data.isEmpty {
                // O iPhone suspende o Spotify depois de pausar: mantém a música na tela, pausada.
                if let old = now {
                    now = Playback(is_playing: false, progress_ms: old.progress_ms, item: old.item,
                                   shuffle_state: old.shuffle_state, repeat_state: old.repeat_state)
                }
            } else {
                now = try JSONDecoder().decode(Playback.self, from: data)
                if let id = (try? JSONDecoder().decode(Seen.self, from: data))?.device?.id {
                    UserDefaults.standard.set(id, forKey: "lastDevice")
                }
            }
            if message?.hasPrefix("Player:") == true { message = nil }
        } catch let error as DecodingError {
            message = "Player: resposta não reconhecida. \(String(describing: error).prefix(160))"
        } catch is CancellationError {
        } catch let error as URLError where error.code == .cancelled || error.code == .networkConnectionLost {
            // Queda rápida de rede (comum ao voltar para o app): a próxima consulta resolve.
        } catch {
            message = "Player: sem resposta. \(lastError.isEmpty ? error.localizedDescription : lastError)"
        }
    }

    func searchAll(_ text: String) async -> Results? {
        var c = URLComponents(); c.queryItems = [.init(name: "q", value: text), .init(name: "type", value: "track,artist,album,playlist"), .init(name: "limit", value: "10")]
        return try? await get("search?" + (c.percentEncodedQuery ?? ""))
    }

    /// Uma capa para cada cartão da busca. Carrega só uma vez.
    func loadCovers(_ names: [String]) async {
        for name in names where covers[name] == nil {
            var c = URLComponents(); c.queryItems = [.init(name: "q", value: name), .init(name: "type", value: "album"), .init(name: "limit", value: "1")]
            let found: Results? = try? await get("search?" + (c.percentEncodedQuery ?? ""))
            if let url = found?.albums?.items.first?.images?.first?.url { covers[name] = url }
        }
    }

    /// Só dá para editar playlist criada por você. As salvas são só para ouvir.
    func owns(_ uri: String) -> Bool {
        guard let mine = me?.id else { return false }
        return playlists.first { $0.uri == uri }?.owner?.id == mine
    }

    func shows() async -> [Show]? {
        let page: Page<SavedShow>? = try? await get("me/shows?limit=50")
        return page?.items.map(\.show)
    }

    func episodes(of show: String) async -> [Episode]? {
        let page: Page<Episode?>? = try? await get("shows/\(show)/episodes?limit=50")
        return page?.items.compactMap { $0 }
    }

    /// Continua de onde parou; um episódio já terminado recomeça.
    func play(_ episode: Episode) async {
        let point = episode.resume_point
        let start = point?.fully_played == true ? 0 : point?.resume_position_ms ?? 0
        await command("play", method: "PUT", body: ["uris": [episode.uri], "position_ms": start])
    }

    func search(_ text: String, offset: Int = 0) async -> [Track] {
        var c = URLComponents(); c.queryItems = [.init(name: "q", value: text), .init(name: "type", value: "track"), .init(name: "limit", value: "10"), .init(name: "offset", value: String(offset))]
        let found: Found? = try? await get("search?" + (c.percentEncodedQuery ?? ""))
        return found?.tracks.items ?? []
    }

    func createPlaylist(_ name: String) async {
        do {
            try await call("me/playlists", method: "POST", body: ["name": name, "public": false])
            await load()
        } catch { message = "Não deu para criar. Saia e entre de novo." }
    }

    /// method: PUT no caminho "" renomeia; POST, PUT e DELETE em "/items" adicionam, movem e removem.
    @discardableResult
    func edit(_ uri: String, _ path: String, method: String, body: [String: Any]) async -> Bool {
        let id = uri.split(separator: ":").last.map(String.init) ?? ""
        do {
            try await call("playlists/\(id)\(path)", method: method, body: body)
            message = nil
            return true
        } catch {
            let need = ["playlist-modify-private", "playlist-modify-public", "ugc-image-upload"].filter { !granted.contains($0) }
            message = need.isEmpty ? "O Spotify recusou a edição. Erro \(lastError)" : "Falta permissão. Toque em Sair e entre de novo."
            return false
        }
    }

    /// Capa da playlist: JPEG em base64, com no máximo 256 KB.
    func setCover(_ uri: String, jpeg: Data) async -> Bool {
        let id = uri.split(separator: ":").last.map(String.init) ?? ""
        do {
            try await call("playlists/\(id)/images", method: "PUT", raw: jpeg.base64EncodedData())
            message = "Capa enviada. Pode demorar um pouco para aparecer."
            return true
        } catch {
            let need = ["playlist-modify-private", "playlist-modify-public", "ugc-image-upload"].filter { !granted.contains($0) }
            message = need.isEmpty ? "O Spotify recusou a capa. Erro \(lastError)" : "Falta permissão. Toque em Sair e entre de novo."
            return false
        }
    }

    func position(at date: Date = .now) -> Double {
        Double(now?.progress_ms ?? 0) / 1000 + (now?.is_playing == true ? max(0, date.timeIntervalSince(fetched)) : 0)
    }

    /// Depois de 10 segundos, "voltar" recomeça a música. Antes disso, vai para a anterior.
    func previous() async {
        if position() > 10 { await seek(0) } else { await command("previous") }
    }

    func isSaved(_ uri: String) async -> Bool {
        let found: [Bool]? = try? await get("me/library/contains?uris=" + uri)
        return found?.first ?? false
    }

    func setSaved(_ uri: String, _ save: Bool) async -> Bool {
        do {
            try await call("me/library?uris=" + uri, method: save ? "PUT" : "DELETE")
            message = nil
            return true
        } catch {
            let scope = uri.contains(":artist:") ? "user-follow-modify" : "user-library-modify"
            message = granted.contains(scope) ? "O Spotify recusou. Erro \(lastError)" : "Falta permissão. Toque em Sair e entre de novo."
            return false
        }
    }

    func artist(_ uri: String) async -> TopArtist? {
        try? await get("artists/" + (uri.split(separator: ":").last.map(String.init) ?? ""))
    }

    func queue() async -> [Track] {
        let found: Queue? = try? await get("me/player/queue")
        return found?.queue ?? []
    }

    func seek(_ seconds: Double) async {
        let target = Int(max(0, seconds) * 1000)
        now?.progress_ms = target
        fetched = .now
        hold = .now + 1.5
        do { try await call("me/player/seek?position_ms=\(target)", method: "PUT") }
        catch { hold = .distantPast; message = "Não deu para pular na música." }
    }

    func albums(of artist: String, groups: String, pages: Int) async -> [Album] {
        let id = artist.split(separator: ":").last.map(String.init) ?? ""
        var all: [Album] = []
        for page in 0..<pages {
            let found: Page<Album>? = try? await get("artists/\(id)/albums?include_groups=\(groups)&limit=10&offset=\(page * 10)")
            all += found?.items ?? []
            if (found?.items.count ?? 0) < 10 { break }
        }
        return all
    }

    func loadDevices() async {
        if let d: Devices = try? await get("me/player/devices") { devices = d.devices }
    }

    func setting(_ path: String, body: [String: Any]? = nil) async {
        do { try await call("me/player" + path, method: "PUT", body: body) }
        catch { hold = .distantPast; message = "O Spotify recusou a mudança. Erro \(lastError)" }
        try? await Task.sleep(for: .milliseconds(500))
        await refresh(); await loadDevices()
    }

    func tracks(of uri: String) async -> [Track]? {
        let part = uri.split(separator: ":").map(String.init)
        guard let kind = part.dropFirst().first, let id = part.last else { return nil }
        // A API entrega no máximo 50 por vez: busca até acabar.
        var all: [Track] = []
        var offset = 0
        while true {
            let query = "?limit=50&offset=\(offset)"
            let batch: [Track]
            let count: Int
            if kind == "album" {
                guard let page: Page<Track> = try? await get("albums/\(id)/tracks" + query) else { break }
                batch = page.items
                count = page.items.count
            } else {
                guard let page: Page<Entry> = try? await get("playlists/\(id)/items" + query) else { break }
                batch = page.items.compactMap { $0.item ?? $0.track }
                count = page.items.count
            }
            all += batch
            if count < 50 { return all }
            offset += 50
        }
        return offset == 0 ? nil : all
    }

    func start(_ context: String, at track: String) async {
        await command("play", method: "PUT", body: ["context_uri": context, "offset": ["uri": track]])
    }

    /// Letras sincronizadas do LRCLIB (serviço aberto, separado do Spotify).
    /// A letra fica guardada no celular depois da primeira vez.
    func lyrics(for track: Track) async -> [Line] {
        let folder = URL.cachesDirectory.appending(path: "letras")
        let file = folder.appending(path: (track.uri.split(separator: ":").last.map(String.init) ?? "faixa") + ".json")
        if let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode([Line].self, from: data) { return saved }
        let lines = await download(for: track)
        if !lines.isEmpty {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? JSONEncoder().encode(lines).write(to: file, options: .atomic)
        }
        return lines
    }

    private func download(for track: Track) async -> [Line] {
        if track.uri.contains(":episode:") { return [] }
        let base: [URLQueryItem] = [.init(name: "track_name", value: track.name),
                                    .init(name: "artist_name", value: track.artists.first?.name ?? "")]
        let seconds = Double(track.duration_ms) / 1000
        var c = URLComponents(string: "https://lrclib.net/api/get")!
        c.queryItems = base + [.init(name: "album_name", value: track.album?.name ?? ""),
                               .init(name: "duration", value: String(Int(seconds)))]
        var exactRecord: Lyrics?
        if let (data, _) = try? await URLSession.shared.data(from: c.url!) {
            exactRecord = try? JSONDecoder().decode(Lyrics.self, from: data)
        }
        var best = exactRecord.map { parse($0) } ?? []
        if best.contains(where: { !$0.words.isEmpty }) { return best }
        // Procura outro registro da mesma gravação que tenha o tempo de cada palavra.
        var search = URLComponents(string: "https://lrclib.net/api/search")!
        search.queryItems = base
        if let (data, _) = try? await URLSession.shared.data(from: search.url!),
           let list = try? JSONDecoder().decode([Lyrics].self, from: data) {
            let gap: (Lyrics) -> Double = { abs(($0.duration ?? 0) - seconds) }
            let close = list.sorted { gap($0) < gap($1) }
            for record in close where gap(record) <= 2 {
                let lines = parse(record)
                if lines.contains(where: { !$0.words.isEmpty }) { return lines }
            }
            if best.isEmpty, let record = close.first(where: { gap($0) <= 10 && !parse($0).isEmpty }) { best = parse(record) }
        }
        return best
    }

    private func parse(_ record: Lyrics) -> [Line] {
        if let file = record.lyricsfile {
            let lines = parseFile(file)
            if !lines.isEmpty { return lines }
        }
        return parseLRC(record.syncedLyrics ?? "")
    }

    private func seconds(_ clock: Substring) -> Double? {
        let part = clock.split(separator: ":")
        guard part.count == 2, let m = Double(part[0]), let s = Double(part[1]) else { return nil }
        return m * 60 + s
    }

    /// LRC comum e a variante com <mm:ss.xx> antes de cada palavra.
    private func parseLRC(_ text: String) -> [Line] {
        var lines: [Line] = []
        for row in text.split(separator: "\n") {
            let half = row.dropFirst().split(separator: "]", maxSplits: 1, omittingEmptySubsequences: false)
            guard half.count == 2, let time = seconds(half[0]) else { continue }
            var plain = ""
            var words: [Word] = []
            for (n, piece) in half[1].split(separator: "<", omittingEmptySubsequences: false).enumerated() {
                let tag = piece.split(separator: ">", maxSplits: 1, omittingEmptySubsequences: false)
                if n > 0, tag.count == 2, let start = seconds(tag[0]) {
                    if let last = words.last, last.end == nil {
                        words[words.count - 1] = Word(offset: last.offset, count: last.count, start: last.start, end: start)
                    }
                    if !tag[1].trimmingCharacters(in: .whitespaces).isEmpty {
                        words.append(Word(offset: plain.count, count: tag[1].count, start: start, end: nil))
                    }
                    plain += tag[1]
                } else {
                    plain += (n > 0 ? "<" : "") + piece
                }
            }
            if words.isEmpty { plain = plain.trimmingCharacters(in: .whitespaces) }
            lines.append(Line(id: lines.count, time: time, text: plain, words: words))
        }
        return lines
    }

    /// Formato "lyricsfile" do LRCLIB: linhas com uma lista de palavras, tempos em milissegundos.
    private func parseFile(_ file: String) -> [Line] {
        struct Entry { var text = ""; var start: Double?; var end: Double? }
        var entries: [(line: Entry, words: [Entry])] = []
        var margin: Int?
        var inside = false
        for raw in file.split(separator: "\n") {
            if !inside { inside = raw.trimmingCharacters(in: .whitespaces) == "lines:"; continue }
            var body = raw.drop { $0 == " " }
            let indent = raw.count - body.count
            let item = body.hasPrefix("- ")
            if indent == 0 && !item { break }
            if margin == nil { margin = indent }
            let isWord = indent > margin! + (item ? 0 : 2)
            if item {
                body = body.dropFirst(2)
                if !isWord { entries.append((Entry(), [])) } else if !entries.isEmpty { entries[entries.count - 1].words.append(Entry()) }
            }
            let pair = body.split(separator: ":", maxSplits: 1)
            guard pair.count == 2, !entries.isEmpty else { continue }
            var value = pair[1].trimmingCharacters(in: .whitespaces)
            if value.hasPrefix("'"), value.count >= 2 {
                value = String(value.dropFirst().dropLast()).replacingOccurrences(of: "''", with: "'")
            } else if value.hasPrefix("\""), let text = try? JSONDecoder().decode(String.self, from: Data(value.utf8)) {
                value = text
            }
            let n = entries.count - 1
            let w = entries[n].words.count - 1
            var entry = isWord && w >= 0 ? entries[n].words[w] : entries[n].line
            switch pair[0] {
            case "text": entry.text = value
            case "start_ms": entry.start = Double(value).map { $0 / 1000 }
            case "end_ms": entry.end = Double(value).map { $0 / 1000 }
            default: break
            }
            if isWord && w >= 0 { entries[n].words[w] = entry } else { entries[n].line = entry }
        }
        return entries.enumerated().compactMap { index, pair in
            guard let time = pair.line.start else { return nil }
            let text = pair.line.text.trimmingCharacters(in: .whitespaces)
            var words: [Word] = []
            var from = text.startIndex
            for word in pair.words {
                let piece = word.text.trimmingCharacters(in: .whitespaces)
                guard let start = word.start, !piece.isEmpty, let range = text.range(of: piece, range: from..<text.endIndex) else { continue }
                words.append(Word(offset: text.distance(from: text.startIndex, to: range.lowerBound), count: piece.count, start: start, end: word.end))
                from = range.upperBound
            }
            return Line(id: index, time: time, text: text, words: words)
        }
    }

    /// BPM pelo catálogo público do Deezer. O Spotify não entrega esse dado para apps novos.
    func bpm(for track: Track) async -> Int? {
        var c = URLComponents(string: "https://api.deezer.com/search")!
        c.queryItems = [.init(name: "q", value: "artist:\"\(track.artists.first?.name ?? "")\" track:\"\(track.name)\""),
                        .init(name: "limit", value: "1")]
        guard let (data, _) = try? await URLSession.shared.data(from: c.url!),
              let id = (try? JSONDecoder().decode(DeezerList.self, from: data))?.data.first?.id,
              let url = URL(string: "https://api.deezer.com/track/\(id)"),
              let (info, _) = try? await URLSession.shared.data(from: url),
              let bpm = (try? JSONDecoder().decode(DeezerTrack.self, from: info))?.bpm, bpm > 0 else { return nil }
        return Int(bpm.rounded())
    }

    /// context: álbum ou playlist. tracks: fila avulsa.
    func play(context: String? = nil, tracks: [String]? = nil) async {
        var body: [String: Any] = [:]
        if let context { body["context_uri"] = context }
        if let tracks { body["uris"] = tracks }
        await command("play", method: "PUT", body: body.isEmpty ? nil : body)
    }

    /// Marca a música na hora, antes de o Spotify responder.
    func preview(_ track: Track, album: Album? = nil) {
        var item = track
        if item.album == nil { item.album = album }
        now = Playback(is_playing: true, progress_ms: 0, item: item, shuffle_state: now?.shuffle_state, repeat_state: now?.repeat_state)
        fetched = .now
        hold = .now + 2
    }

    /// Muda a tela na hora; o Spotify confirma depois.
    private func guess(playing: Bool? = nil, shuffle: Bool? = nil, mode: String? = nil) {
        guard let old = now else { return }
        let progress = Int(position() * 1000)
        now = Playback(is_playing: playing ?? old.is_playing, progress_ms: progress, item: old.item,
                       shuffle_state: shuffle ?? old.shuffle_state, repeat_state: mode ?? old.repeat_state)
        fetched = .now
        hold = .now + 2
    }

    func togglePlay() async {
        let playing = now?.is_playing == true
        guess(playing: !playing)
        if playing { await command("pause", method: "PUT") } else { await command("play", method: "PUT") }
    }

    func toggleShuffle() async {
        let on = !(now?.shuffle_state ?? false)
        guess(shuffle: on)
        await setting("/shuffle?state=\(on)")
    }

    func cycleRepeat() async {
        let old = now?.repeat_state ?? "off"
        let next = old == "off" ? "context" : old == "context" ? "track" : "off"
        guess(mode: next)
        await setting("/repeat?state=\(next)")
    }

    /// O Spotify às vezes aceita o play e não toca nada. Confere de verdade e, se preciso, acorda o app.
    private func confirm(_ body: [String: Any]?) async {
        for _ in 0..<2 {
            try? await Task.sleep(for: .milliseconds(800))
            // Se nem der para conferir, não faz nada: melhor não trocar de app à toa.
            guard let data = try? await call("me/player?additional_types=episode") else { return }
            if (try? JSONDecoder().decode(Playback.self, from: data))?.is_playing == true {
                hold = .distantPast
                await refresh()
                return
            }
        }
        hold = .distantPast
        await refresh()
        message = "O Spotify estava dormindo. Volte para o Spot que a música é enviada de novo."
        if !retrying {
            waiting = (body, .now)
            await UIApplication.shared.open(URL(string: "spotify:")!)
        }
    }

    /// Chamado quando o app volta para a frente.
    func resume() async {
        guard let pending = waiting else { return }
        waiting = nil
        guard Date.now.timeIntervalSince(pending.date) < 90 else { return }
        retrying = true
        defer { retrying = false }
        try? await Task.sleep(for: .seconds(1))
        await command("play", method: "PUT", body: pending.body)
    }

    func command(_ name: String, method: String = "POST", body: [String: Any]? = nil, retry: Bool = true) async {
        lastError = ""
        if retry, (try? await call("me/player/\(name)", method: method, body: body)) != nil {
            message = nil
            try? await Task.sleep(for: .milliseconds(250))
            if name == "play" { await confirm(body) } else { await refresh() }
            return
        }
        do {
            let d: Devices = try await get("me/player/devices")
            // Ordem: o aparelho ativo, o último usado, um celular, qualquer um. Sem lista, tenta o último mesmo assim.
            let last = UserDefaults.standard.string(forKey: "lastDevice")
            let choice = d.devices.first { $0.is_active } ?? d.devices.first { $0.id == last }
                ?? d.devices.first { $0.type == "Smartphone" } ?? d.devices.first
            guard let id = choice?.id ?? last else {
                message = "Abra o Spotify uma vez, volte aqui e toque de novo."
                await UIApplication.shared.open(URL(string: "spotify:")!)
                return
            }
            try await call("me/player/\(name)\(name.contains("?") ? "&" : "?")device_id=\(id)", method: method, body: body)
            message = nil
            try? await Task.sleep(for: .milliseconds(500))
            if name == "play" { await confirm(body) } else { await refresh() }
        } catch {
            if retry, method == "PUT", ["404", "500", "502", "503"].contains(where: lastError.hasPrefix) {
                try? await Task.sleep(for: .seconds(1))
                await command(name, method: method, body: body, retry: false)
                return
            }
            hold = .distantPast
            if lastError.hasPrefix("404") {
                message = "Abra o Spotify uma vez, volte aqui e toque de novo."
                await UIApplication.shared.open(URL(string: "spotify:")!)
                return
            }
            message = "O Spotify recusou o comando. Erro \(lastError.isEmpty ? error.localizedDescription : lastError)"
            await refresh()
        }
    }
}
