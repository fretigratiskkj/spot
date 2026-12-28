import SwiftUI
import PhotosUI

struct Cover: View {
    let url: URL?
    var radius: CGFloat = 10
    var body: some View {
        Color.gray.opacity(0.2)
            .aspectRatio(1, contentMode: .fit)
            .overlay { AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Image(systemName: "music.note") } }
            .clipShape(.rect(cornerRadius: radius))
    }
}

struct Backdrop: View {
    @Environment(Spotify.self) private var spotify
    @AppStorage("blurArt") private var blurArt = true
    @AppStorage("blur") private var blur = 90.0
    @AppStorage("strength") private var strength = 0.35
    var body: some View {
        ZStack {
            Color(red: 0.21, green: 0.2, blue: 0.25)
            if blurArt {
                AsyncImage(url: spotify.now?.item?.album?.images?.first?.url) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
                    .blur(radius: blur).opacity(strength)
            }
        }.ignoresSafeArea()
    }
}

struct Item: Identifiable {
    let id: String
    let name: String
    let detail: String
    let url: URL?
    var round = false
}

struct Home: View {
    @Environment(Spotify.self) private var spotify
    @AppStorage("corner") private var corner = 10.0
    @State private var filter = "Tudo"
    @State private var profile = false

    private var albums: [Item] {
        spotify.albums.map { Item(id: $0.uri, name: $0.name, detail: $0.artists?.first?.name ?? "Álbum", url: $0.images?.first?.url) }
    }
    private var playlists: [Item] {
        spotify.playlists.map { Item(id: $0.uri, name: $0.name, detail: "Playlist", url: $0.images?.first?.url) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    HStack {
                        ForEach(["Tudo", "Álbuns", "Playlists"], id: \.self) { name in
                            Button(name) { filter = name }
                                .font(.subheadline.bold())
                                .padding(.horizontal, 16).padding(.vertical, 8)
                                .foregroundStyle(filter == name ? .black : .white)
                                .background(filter == name ? Color.white : Color.white.opacity(0.1), in: .capsule)
                        }
                    }.buttonStyle(.plain).padding(.horizontal)
                    if let m = spotify.message { Text(m).padding(.horizontal) }
                    quickGrid
                    if filter == "Tudo" {
                        shelf("Voltar a ouvir", spotify.recent.compactMap { t in
                            t.album.map { Item(id: $0.uri, name: $0.name, detail: t.artists.first?.name ?? "", url: $0.images?.first?.url) }
                        })
                        shelf("Seus artistas", spotify.artists.map { Item(id: $0.uri, name: $0.name, detail: "Artista", url: $0.images?.first?.url, round: true) })
                    }
                    if filter != "Playlists" { shelf("Seus álbuns", albums) }
                    if filter != "Álbuns" { shelf("Suas playlists", playlists) }
                }.padding(.vertical)
            }
            .background { Backdrop() }
            .navigationTitle("Início")
            .toolbar {
                Button { profile = true } label: {
                    Cover(url: spotify.me?.images?.first?.url, radius: 16).frame(width: 32)
                }.accessibilityLabel("Perfil")
            }
            .sheet(isPresented: $profile) {
                NavigationStack {
                    Profile()
                        .navigationTitle("Configurações")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar { Button("Fechar", systemImage: "xmark") { profile = false } }
                }
                .presentationDragIndicator(.visible)
            }
            .refreshable { await spotify.load() }
        }
    }

    private var quickGrid: some View {
        let source = filter == "Álbuns" ? albums : filter == "Playlists" ? playlists : Array(albums.prefix(4)) + Array(playlists.prefix(4))
        return LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
            ForEach(source.prefix(8)) { item in
                NavigationLink { Detail(item: item) } label: {
                    HStack(spacing: 8) {
                        Cover(url: item.url, radius: 0).frame(width: 56)
                        Text(item.name).font(.footnote.bold()).lineLimit(2)
                        Spacer(minLength: 0)
                    }
                    .background(.white.opacity(0.08))
                    .clipShape(.rect(cornerRadius: corner))
                }.buttonStyle(.plain)
            }
        }.padding(.horizontal)
    }

    private func card(_ item: Item) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Cover(url: item.url, radius: item.round ? 75 : corner)
            Text(item.name).font(.subheadline.bold()).lineLimit(1)
            Text(item.detail).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
        }.frame(width: 150)
    }

    private func shelf(_ title: String, _ items: [Item]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.title2.bold()).padding(.horizontal)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(items) { item in
                        if item.round {
                            NavigationLink { ArtistView(item: item) } label: { card(item) }.buttonStyle(.plain)
                        } else {
                            NavigationLink { Detail(item: item) } label: { card(item) }.buttonStyle(.plain)
                        }
                    }
                }.padding(.horizontal)
            }
        }
    }
}

struct Profile: View {
    @Environment(Spotify.self) private var spotify
    @AppStorage("blurArt") private var blurArt = true
    @AppStorage("corner") private var corner = 10.0
    @AppStorage("accent") private var accent = "Rosa"
    @AppStorage("awake") private var awake = false
    @AppStorage("blur") private var blur = 90.0
    @AppStorage("strength") private var strength = 0.35
    @AppStorage("grid") private var grid = false
    @AppStorage("lyricSize") private var lyricSize = 22.0
    @AppStorage("lyricOffset") private var lyricOffset = 0.0
    @AppStorage("lyricVideo") private var lyricVideo = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        Form {
            Section {
                HStack(spacing: 16) {
                    Cover(url: spotify.me?.images?.first?.url, radius: 36).frame(width: 72)
                    Text(spotify.me?.display_name ?? "Sua conta").font(.title2.bold())
                }
                Button("Mudar foto e nome no Spotify") { if let url = URL(string: "spotify:") { openURL(url) } }
                Button("Sair") { spotify.logout() }
            }
            Section("Reprodução") {
                Toggle("Aleatório", isOn: Binding(
                    get: { spotify.now?.shuffle_state ?? false },
                    set: { on in Task { await spotify.setting("/shuffle?state=\(on)") } }))
                Picker("Repetir", selection: Binding(
                    get: { spotify.now?.repeat_state ?? "off" },
                    set: { mode in Task { await spotify.setting("/repeat?state=\(mode)") } })) {
                    Text("Não").tag("off"); Text("Tudo").tag("context"); Text("Uma").tag("track")
                }
            }
            Section("Tocar em") {
                ForEach(spotify.devices, id: \.id) { device in
                    Button {
                        if let id = device.id { Task { await spotify.setting("", body: ["device_ids": [id]]) } }
                    } label: {
                        Label(device.name, systemImage: device.is_active ? "speaker.wave.2.fill" : "hifispeaker")
                    }
                }
            }
            Section("Aparência") {
                Toggle("Capa desfocada no fundo", isOn: $blurArt)
                LabeledContent("Desfoque") { Slider(value: $blur, in: 10...140) }
                LabeledContent("Intensidade") { Slider(value: $strength, in: 0.05...0.8) }
                LabeledContent("Cantos") { Slider(value: $corner, in: 0...24) }
                Picker("Cor de destaque", selection: $accent) {
                    ForEach(accentColors.keys.sorted(), id: \.self) { Text($0).tag($0) }
                }
                Toggle("Biblioteca em grade", isOn: $grid)
            }
            Section("Letras") {
                Picker("Estilo", selection: $lyricVideo) {
                    Text("Nova (centralizada)").tag(false)
                    Text("Karaokê (letra por letra)").tag(true)
                }
                LabeledContent("Tamanho") { Slider(value: $lyricSize, in: 16...34, step: 2) }
                Stepper("Ajuste de tempo: \(lyricOffset, specifier: "%+.1f") s", value: $lyricOffset, in: -5...5, step: 0.5)
            }
            Section("Tela e armazenamento") {
                Toggle("Manter a tela ligada", isOn: $awake)
                Button("Limpar cache de capas") { URLCache.shared.removeAllCachedResponses() }
            }
            Section {
                Button("Abrir o Spotify") { if let url = URL(string: "spotify:") { openURL(url) } }
            } header: { Text("Ajustes que ficam no Spotify") } footer: {
                Text("Qualidade de áudio, economia de dados, downloads, equalizador, crossfade, privacidade e notificações.")
            }
            if let m = spotify.message { Text(m) }
        }
        .task { await spotify.loadDevices() }
    }
}

struct Search: View {
    @Environment(Spotify.self) private var spotify
    var target: String? = nil
    @State private var added: Set<String> = []
    @State private var text = ""
    @State private var results: Results?
    @State private var loading = false
    @State private var filter = "Tudo"
    @State private var profile = false
    @FocusState private var typing: Bool
    @AppStorage("searches") private var saved = ""

    private let categories: [(String, Color)] = [
        ("Lançamentos", .red), ("Brasil", .indigo), ("Pop", .cyan), ("MPB", .blue),
        ("Sertanejo", .orange), ("Funk", .blue), ("Samba", .green), ("Pagode", .mint),
        ("Rock", .red), ("Hip Hop", .gray), ("Forró", .orange), ("Eletrônica", .purple),
        ("Gospel", .teal), ("Indie", .pink), ("Romântica", .pink), ("Treino", .red)
    ]
    private var recent: [String] { saved.split(separator: "\n").map(String.init) }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    header
                    field
                    if let m = spotify.message { Text(m).font(.footnote) }
                    if !text.isEmpty { found }
                    else if typing && !recent.isEmpty { history }
                    else { browse }
                }.padding()
            }
            .scrollDismissesKeyboard(.immediately)
            .background { Backdrop() }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $profile) {
                NavigationStack {
                    Profile()
                        .navigationTitle("Configurações")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar { Button("Fechar", systemImage: "xmark") { profile = false } }
                }
            }
            .task { await spotify.loadCovers(categories.map(\.0)) }
            .task(id: text) {
                results = nil
                loading = !text.isEmpty
                if text.isEmpty { filter = "Tudo"; return }
                try? await Task.sleep(for: .milliseconds(400))
                if Task.isCancelled { return }
                let response = await spotify.searchAll(text)
                if Task.isCancelled { return }
                results = response
                loading = false
            }
        }
    }

    private var header: some View {
        HStack {
            Text(target == nil ? "Explorar" : "Adicionar músicas").font(.largeTitle.bold())
            Spacer()
            if target == nil {
                Button { profile = true } label: {
                    Cover(url: spotify.me?.images?.first?.url, radius: 18).frame(width: 36)
                }.buttonStyle(.plain).accessibilityLabel("Perfil")
            }
        }
    }

    private var field: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Músicas, artistas ou álbuns", text: $text)
                .focused($typing)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .onSubmit { remember() }
            if typing || !text.isEmpty {
                Button("Cancelar", systemImage: "xmark") { text = ""; typing = false }
                    .labelStyle(.iconOnly).buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16).frame(height: 48)
        .glassEffect(.regular, in: .capsule)
    }

    @ViewBuilder private var history: some View {
        HStack {
            Text("Buscas recentes").font(.title3.bold())
            Spacer()
            Button("Limpar") { saved = "" }.font(.footnote)
        }
        ForEach(recent, id: \.self) { term in
            Button { text = term } label: {
                Label(term, systemImage: "clock").frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
            }.buttonStyle(.plain)
        }
    }

    @ViewBuilder private var browse: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
            ForEach(categories, id: \.0) { name, color in
                Button {
                    text = name
                    if target == nil { filter = "Playlists" }
                } label: {
                    HStack(alignment: .top, spacing: 6) {
                        Text(name).font(.subheadline.bold()).lineLimit(2).minimumScaleFactor(0.8)
                        Spacer(minLength: 0)
                        Cover(url: spotify.covers[name], radius: 6).frame(width: 52)
                            .shadow(radius: 6, y: 3).frame(maxHeight: .infinity, alignment: .bottom)
                    }
                    .foregroundStyle(.white)
                    .padding(12)
                    .frame(height: 92)
                    .background(LinearGradient(colors: [color.opacity(0.8), color.opacity(0.3)], startPoint: .top, endPoint: .bottom))
                    .clipShape(.rect(cornerRadius: 14))
                    .overlay { RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.1)) }
                }.buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder private var found: some View {
        if target == nil {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(["Tudo", "Músicas", "Artistas", "Álbuns", "Playlists"], id: \.self) { name in
                        Button(name) { filter = name }
                            .font(.subheadline.bold())
                            .padding(.horizontal, 16).padding(.vertical, 8)
                            .foregroundStyle(filter == name ? .black : .white)
                            .background(filter == name ? Color.white : Color.white.opacity(0.1), in: .capsule)
                    }
                }.buttonStyle(.plain)
            }
        }
        if loading {
            ProgressView().frame(maxWidth: .infinity)
        } else if let results {
            let tracks = results.tracks?.items ?? []
            let artists = results.artists?.items ?? []
            let albums = results.albums?.items ?? []
            let playlists = (results.playlists?.items ?? []).compactMap { $0 }
            if target != nil {
                ForEach(tracks, id: \.uri) { song($0) }
            } else {
                if filter == "Tudo", let top = artists.first, top.name.localizedCaseInsensitiveContains(text) {
                    artist(top)
                }
                if filter == "Tudo" || filter == "Músicas" {
                    ForEach(filter == "Tudo" ? Array(tracks.prefix(4)) : tracks, id: \.uri) { song($0) }
                }
                if filter == "Artistas" { ForEach(artists, id: \.uri) { artist($0) } }
                if filter == "Tudo" || filter == "Álbuns" {
                    ForEach(filter == "Tudo" ? Array(albums.prefix(3)) : albums, id: \.uri) { album in
                        link(Item(id: album.uri, name: album.name, detail: "Álbum • " + (album.artists?.first?.name ?? ""), url: album.images?.first?.url))
                    }
                }
                if filter == "Tudo" || filter == "Playlists" {
                    ForEach(filter == "Tudo" ? Array(playlists.prefix(3)) : playlists, id: \.uri) { list in
                        link(Item(id: list.uri, name: list.name, detail: "Playlist • " + (list.owner?.display_name ?? ""), url: list.images?.first?.url))
                    }
                }
            }
            let count: Int = filter == "Músicas" ? tracks.count : filter == "Artistas" ? artists.count
                : filter == "Álbuns" ? albums.count : filter == "Playlists" ? playlists.count
                : tracks.count + artists.count + albums.count + playlists.count
            if count == 0 { Text("Nada encontrado.").foregroundStyle(.secondary) }
        } else {
            Text("Não deu para buscar. Tente de novo.").foregroundStyle(.secondary)
        }
    }

    private func remember() {
        let term = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if term.isEmpty { return }
        saved = ([term] + recent.filter { $0 != term }).prefix(6).joined(separator: "\n")
    }

    private func row(_ item: Item) -> some View {
        HStack(spacing: 12) {
            Cover(url: item.url, radius: item.round ? 26 : 6).frame(width: 52)
            VStack(alignment: .leading) {
                Text(item.name).lineLimit(1)
                Text(item.detail).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }.contentShape(.rect)
    }

    private func song(_ track: Track) -> some View {
        Button {
            remember()
            Task {
                guard let target else { await spotify.play(tracks: [track.uri]); return }
                if await spotify.edit(target, "/items", method: "POST", body: ["uris": [track.uri]]) { added.insert(track.uri) }
            }
        } label: {
            HStack {
                row(Item(id: track.uri, name: track.name, detail: "Música • " + track.artists.map(\.name).joined(separator: ", "), url: track.album?.images?.first?.url))
                if target != nil { Image(systemName: added.contains(track.uri) ? "checkmark.circle.fill" : "plus.circle") }
            }
        }.buttonStyle(.plain).addToPlaylist(track)
    }

    private func artist(_ found: TopArtist) -> some View {
        let item = Item(id: found.uri, name: found.name, detail: "Artista", url: found.images?.first?.url, round: true)
        return NavigationLink { ArtistView(item: item) } label: { row(item) }
            .buttonStyle(.plain).simultaneousGesture(TapGesture().onEnded { remember() })
    }

    private func link(_ item: Item) -> some View {
        NavigationLink { Detail(item: item) } label: { row(item) }
            .buttonStyle(.plain).simultaneousGesture(TapGesture().onEnded { remember() })
    }
}

let accentColors: [String: Color] = ["Rosa": .pink, "Verde": .green, "Azul": .blue, "Roxo": .purple, "Laranja": .orange]

struct Library: View {
    @Environment(Spotify.self) private var spotify
    @AppStorage("grid") private var grid = false
    @State private var filter = ""
    @State private var order = "Recentes"
    @State private var text = ""
    @State private var creating = false
    @State private var newName = ""

    private var items: [Item] {
        var all: [Item] = []
        if filter == "" || filter == "Playlists" {
            all += spotify.playlists.map { Item(id: $0.uri, name: $0.name, detail: "Playlist • " + ($0.owner?.display_name ?? ""), url: $0.images?.first?.url) }
        }
        if filter == "" || filter == "Álbuns" {
            all += spotify.albums.map { Item(id: $0.uri, name: $0.name, detail: "Álbum • " + ($0.artists?.first?.name ?? ""), url: $0.images?.first?.url) }
        }
        if filter == "" || filter == "Artistas" {
            all += spotify.followed.map { Item(id: $0.uri, name: $0.name, detail: "Artista", url: $0.images?.first?.url, round: true) }
        }
        if !text.isEmpty { all = all.filter { $0.name.localizedCaseInsensitiveContains(text) || $0.detail.localizedCaseInsensitiveContains(text) } }
        if order == "Alfabética" { return all.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending } }
        if order == "Criador" { return all.sorted { $0.detail < $1.detail } }
        let played = spotify.recent.compactMap { $0.album?.uri }
        return all.enumerated().sorted {
            (played.firstIndex(of: $0.element.id) ?? Int.max, $0.offset) < (played.firstIndex(of: $1.element.id) ?? Int.max, $1.offset)
        }.map(\.element)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        ForEach(["Playlists", "Álbuns", "Artistas"], id: \.self) { name in
                            Button(name) { filter = filter == name ? "" : name }
                                .font(.subheadline.bold())
                                .padding(.horizontal, 16).padding(.vertical, 8)
                                .foregroundStyle(filter == name ? .black : .white)
                                .background(filter == name ? Color.white : Color.white.opacity(0.12), in: .capsule)
                        }
                    }.buttonStyle(.plain)
                    HStack {
                        Menu {
                            Picker("Ordem", selection: $order) {
                                ForEach(["Recentes", "Alfabética", "Criador"], id: \.self) { Text($0).tag($0) }
                            }
                        } label: { Label(order, systemImage: "arrow.up.arrow.down").font(.subheadline.bold()) }
                        Spacer()
                        Button("Grade", systemImage: grid ? "list.bullet" : "square.grid.2x2") { grid.toggle() }.labelStyle(.iconOnly)
                    }.foregroundStyle(.white)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .top), count: grid ? 3 : 1), spacing: 14) {
                        if filter == "" || filter == "Playlists" {
                            NavigationLink { Liked() } label: { cell(nil) }.buttonStyle(.plain)
                        }
                        ForEach(items) { item in
                            if item.round {
                                NavigationLink { ArtistView(item: item) } label: { cell(item) }.buttonStyle(.plain)
                            } else {
                                NavigationLink { Detail(item: item) } label: { cell(item) }.buttonStyle(.plain)
                            }
                        }
                    }
                }.padding(.horizontal)
            }
            .background { Backdrop() }
            .navigationTitle("Sua Biblioteca")
            .searchable(text: $text, prompt: "Buscar na biblioteca")
            .toolbar { Button("Criar playlist", systemImage: "plus") { creating = true } }
            .alert("Nova playlist", isPresented: $creating) {
                TextField("Nome", text: $newName)
                Button("Criar") { let name = newName; newName = ""; if !name.isEmpty { Task { await spotify.createPlaylist(name) } } }
                Button("Cancelar", role: .cancel) {}
            }
            .refreshable { await spotify.load() }
        }
    }

    /// item nil = Músicas curtidas
    private func cell(_ item: Item?) -> some View {
        let layout = grid ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Group {
                if let item {
                    Cover(url: item.url, radius: item.round ? 60 : 6)
                } else {
                    LinearGradient(colors: [.indigo, .mint.opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing)
                        .aspectRatio(1, contentMode: .fit)
                        .overlay { Image(systemName: "heart.fill").font(.title3) }
                        .clipShape(.rect(cornerRadius: 6))
                }
            }.frame(maxWidth: grid ? .infinity : 64)
            VStack(alignment: .leading, spacing: 3) {
                Text(item?.name ?? "Músicas curtidas").font(grid ? .footnote.bold() : .body.bold()).lineLimit(2)
                Text(item?.detail ?? "Playlist").font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            }
            if !grid { Spacer(minLength: 0) }
        }.contentShape(.rect)
    }
}

struct Liked: View {
    @Environment(Spotify.self) private var spotify
    @AppStorage("accent") private var accent = "Rosa"
    @State private var query = ""

    private var shown: [Track] {
        spotify.liked.filter { query.isEmpty || ($0.name + $0.artists.map(\.name).joined()).localizedCaseInsensitiveContains(query) }
    }

    /// O Spotify recusa filas enormes: manda 100 por vez, sem arquivos locais.
    private func queue(_ tracks: some Sequence<Track>) -> [String] {
        Array(tracks.lazy.map(\.uri).filter { !$0.hasPrefix("spotify:local:") }.prefix(100))
    }

    var body: some View {
        let list = shown
        List {
            VStack(alignment: .leading, spacing: 14) {
                Image(systemName: "heart.fill").font(.system(size: 80)).foregroundStyle(.white)
                    .frame(width: 200, height: 200)
                    .background(LinearGradient(colors: [.indigo, .mint.opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: 14))
                    .shadow(radius: 20, y: 10)
                    .frame(maxWidth: .infinity)
                Text("Músicas curtidas").font(.title.bold())
                if let m = spotify.message { Text(m).font(.footnote) }
                HStack(spacing: 24) {
                    Text("\(spotify.liked.count) músicas" + (spotify.loadingLiked ? " • carregando…" : "")).font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        Task { await spotify.play(tracks: queue(list.shuffled())) }
                    } label: { Image(systemName: "shuffle").font(.title3) }.accessibilityLabel("Aleatório")
                    Button { Task { await spotify.play(tracks: queue(list)) } } label: {
                        Image(systemName: "play.fill").font(.title2).foregroundStyle(.black)
                            .frame(width: 56, height: 56)
                            .background(accentColors[accent] ?? .pink, in: .circle)
                    }.accessibilityLabel("Tocar")
                }.buttonStyle(.borderless).disabled(list.isEmpty)
            }
            .listRowBackground(Color.clear).listRowSeparator(.hidden)
            ForEach(Array(list.enumerated()), id: \.offset) { index, track in
                Button {
                    Task { await spotify.play(tracks: queue(list[index...])) }
                } label: {
                    HStack(spacing: 12) {
                        Cover(url: track.album?.images?.first?.url, radius: 6).frame(width: 48)
                        VStack(alignment: .leading) {
                            Text(track.name).lineLimit(1)
                                .foregroundStyle(spotify.now?.item?.uri == track.uri ? (accentColors[accent] ?? .pink) : .primary)
                            Text(track.artists.map(\.name).joined(separator: ", "))
                                .font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }.contentShape(.rect)
                }
                .buttonStyle(.plain).listRowBackground(Color.clear).listRowSeparator(.hidden)
                .addToPlaylist(track)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background { Backdrop() }
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "Encontrar nas curtidas")
        .refreshable { await spotify.load() }
    }
}

struct MiniPlayer: View {
    @Environment(Spotify.self) private var spotify
    var body: some View {
        HStack(spacing: 12) {
            Cover(url: spotify.now?.item?.album?.images?.first?.url, radius: 6).frame(width: 32)
            Text(spotify.now?.item?.name ?? "Nada tocando").lineLimit(1)
            Spacer()
            Button(spotify.now?.is_playing == true ? "Pausar" : "Tocar",
                   systemImage: spotify.now?.is_playing == true ? "pause.fill" : "play.fill") {
                Task {
                    if spotify.now?.is_playing == true { await spotify.command("pause", method: "PUT") }
                    else { await spotify.play() }
                }
            }.labelStyle(.iconOnly)
        }
        .padding(.horizontal)
        .contentShape(.rect)
    }
}

struct NowPlaying: View {
    @Environment(Spotify.self) private var spotify
    @State private var showLyrics = false
    @State private var zoom = false
    @State private var artist: Item?
    var body: some View {
        let track = spotify.now?.item
        let art = track?.album?.images?.first?.url
        let playing = spotify.now?.is_playing == true
        VStack(spacing: 28) {
            if showLyrics {
                LyricsView()
            } else {
              Cover(url: art, radius: 16)
                .onTapGesture { zoom = true }
                .fullScreenCover(isPresented: $zoom) { CoverViewer(url: art) }
                .scaleEffect(playing ? 1 : 0.82)
                .shadow(radius: 24, y: 12)
                .animation(.spring(duration: 0.45), value: playing)
            }
            Button(showLyrics ? "Mostrar capa" : "Letra", systemImage: "quote.bubble") { showLyrics.toggle() }
            VStack(alignment: .leading) {
                Text(track?.name ?? "Nada tocando").font(.title2.bold()).lineLimit(1)
                Button(track?.artists.map(\.name).joined(separator: ", ") ?? "") {
                    if let first = track?.artists.first, let uri = first.uri {
                        artist = Item(id: uri, name: first.name, detail: "Artista", url: spotify.followed.first { $0.uri == uri }?.images?.first?.url, round: true)
                    }
                }.buttonStyle(.plain).foregroundStyle(.secondary).lineLimit(1)
                .sheet(item: $artist) { item in NavigationStack { ArtistView(item: item) } }
            }.frame(maxWidth: .infinity, alignment: .leading)
            SeekBar()
            GlassEffectContainer {
                HStack(spacing: 24) {
                    control("backward.fill", "Anterior") { await spotify.command("previous") }
                    control(playing ? "pause.fill" : "play.fill", playing ? "Pausar" : "Tocar") {
                        if playing { await spotify.command("pause", method: "PUT") } else { await spotify.play() }
                    }
                    control("forward.fill", "Próxima") { await spotify.command("next") }
                }
            }
            if let m = spotify.message { Text(m).font(.footnote) }
        }
        .padding(28)
        .frame(maxHeight: .infinity)
        .background {
            AsyncImage(url: art) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
                .blur(radius: 70).opacity(0.55).ignoresSafeArea()
        }
        .tint(.primary)
    }

    private func control(_ icon: String, _ label: String, action: @escaping () async -> Void) -> some View {
        Button { Task { await action() } } label: {
            Image(systemName: icon).font(.title).frame(width: 48, height: 48)
        }
        .buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel(label)
    }
}

struct Detail: View {
    @Environment(Spotify.self) private var spotify
    @AppStorage("accent") private var accent = "Rosa"
    let item: Item
    @State private var tracks: [Track]?
    @State private var loading = true
    @State private var renaming = false
    @State private var newName = ""
    @State private var title: String?
    @State private var adding = false
    @State private var zoom = false
    @State private var query = ""
    @State private var sorting = "Original"
    private var shown: [Track] {
        let all = (tracks ?? []).filter { query.isEmpty || ($0.name + $0.artists.map(\.name).joined()).localizedCaseInsensitiveContains(query) }
        if sorting == "Título" { return all.sorted { $0.name < $1.name } }
        if sorting == "Artista" { return all.sorted { ($0.artists.first?.name ?? "") < ($1.artists.first?.name ?? "") } }
        return all
    }
    @State private var picked: PhotosPickerItem?
    private var editable: Bool { item.id.contains(":playlist:") }

    var body: some View {
        List {
            VStack(spacing: 12) {
                Cover(url: item.url, radius: 14).frame(width: 220)
                    .onTapGesture { zoom = true }
                    .fullScreenCover(isPresented: $zoom) { CoverViewer(url: item.url) }
                Text(title ?? item.name).font(.title2.bold()).frame(maxWidth: .infinity, alignment: .leading)
                if let m = spotify.message { Text(m).font(.footnote) }
                HStack(spacing: 24) {
                    ShareLink(item: URL(string: "https://open.spotify.com/" + item.id.split(separator: ":").dropFirst().joined(separator: "/"))!) {
                        Image(systemName: "square.and.arrow.up")
                    }.accessibilityLabel("Compartilhar")
                    Menu {
                        Picker("Classificar", selection: $sorting) { ForEach(["Original", "Título", "Artista"], id: \.self) { Text($0).tag($0) } }
                    } label: { Image(systemName: "arrow.up.arrow.down") }.accessibilityLabel("Classificar")
                    Spacer()
                    Button {
                        Task { await spotify.play(context: item.id); await spotify.setting("/shuffle?state=true") }
                    } label: { Image(systemName: "shuffle") }.accessibilityLabel("Aleatório")
                    Button { Task { await spotify.play(context: item.id) } } label: {
                        Image(systemName: "play.fill").font(.title2).foregroundStyle(.black)
                            .frame(width: 56, height: 56)
                            .background(accentColors[accent] ?? .pink, in: .circle)
                    }.accessibilityLabel("Tocar")
                }.buttonStyle(.borderless).font(.title3).tint(.secondary)
                if editable {
                    Button("Adicionar músicas", systemImage: "plus") { adding = true }.buttonStyle(.glass)
                    PhotosPicker(selection: $picked, matching: .images) { Label("Trocar capa", systemImage: "photo") }.buttonStyle(.glass)
                }
            }
            .frame(maxWidth: .infinity)
            .listRowBackground(Color.clear)
            if loading { ProgressView() }
            else if tracks == nil { Text("O Spotify não libera a lista desta playlist, mas dá para tocar.") }
            ForEach(Array(shown.enumerated()), id: \.offset) { index, track in
                Button { Task { await spotify.start(item.id, at: track.uri) } } label: {
                    HStack(spacing: 12) {
                        Text("\(index + 1)").foregroundStyle(.secondary).frame(width: 28)
                        VStack(alignment: .leading) {
                            Text(track.name).lineLimit(1)
                                .foregroundStyle(spotify.now?.item?.uri == track.uri ? Color.pink : Color.primary)
                            Text(track.artists.map(\.name).joined(separator: ", ")).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
                .buttonStyle(.plain).listRowBackground(Color.clear)
                .addToPlaylist(track)
            }
            .onDelete(perform: editable && query.isEmpty && sorting == "Original" ? remove : nil)
            .onMove(perform: editable && query.isEmpty && sorting == "Original" ? move : nil)
        }
        .toolbar {
            if editable {
                Button("Renomear", systemImage: "pencil") { newName = title ?? item.name; renaming = true }
                EditButton()
            }
        }
        .sheet(isPresented: $adding, onDismiss: { Task { tracks = await spotify.tracks(of: item.id) } }) {
            Search(target: item.id)
        }
        .onChange(of: picked) { _, choice in
            Task {
                guard let data = try? await choice?.loadTransferable(type: Data.self), let image = UIImage(data: data) else { return }
                let side = min(image.size.width, image.size.height)
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1
                let square = UIGraphicsImageRenderer(size: CGSize(width: 500, height: 500), format: format).image { _ in
                    let k = 500 / side
                    image.draw(in: CGRect(x: (500 - image.size.width * k) / 2, y: (500 - image.size.height * k) / 2,
                                          width: image.size.width * k, height: image.size.height * k))
                }
                if let jpeg = square.jpegData(compressionQuality: 0.7), await spotify.setCover(item.id, jpeg: jpeg) { await spotify.load() }
            }
        }
        .alert("Renomear playlist", isPresented: $renaming) {
            TextField("Nome", text: $newName)
            Button("Salvar") {
                let name = newName
                Task { if !name.isEmpty, await spotify.edit(item.id, "", method: "PUT", body: ["name": name]) { title = name; await spotify.load() } }
            }
            Button("Cancelar", role: .cancel) {}
        }
        .listStyle(.plain)
        .searchable(text: $query, prompt: "Encontrar nesta página")
        .scrollContentBackground(.hidden)
        .background { Backdrop() }
        .task { tracks = await spotify.tracks(of: item.id); loading = false }
    }

    private func remove(_ offsets: IndexSet) {
        guard let list = tracks else { return }
        let gone = offsets.map { ["uri": list[$0].uri] }
        Task {
            await spotify.edit(item.id, "/items", method: "DELETE", body: ["items": gone])
            tracks = await spotify.tracks(of: item.id)
        }
    }

    private func move(_ source: IndexSet, _ destination: Int) {
        guard let from = source.first else { return }
        tracks?.move(fromOffsets: source, toOffset: destination)
        Task {
            if await spotify.edit(item.id, "/items", method: "PUT", body: ["range_start": from, "insert_before": destination]) { return }
            tracks = await spotify.tracks(of: item.id)
        }
    }
}

struct LyricsView: View {
    @Environment(Spotify.self) private var spotify
    @State private var lines: [Line] = []
    @State private var nudge = 0.0
    @AppStorage("lyricSize") private var lyricSize = 22.0
    @AppStorage("lyricOffset") private var lyricOffset = 0.0
    @AppStorage("lyricVideo") private var fromVideo = false

    var body: some View {
        VStack {
            TimelineView(.animation(paused: spotify.now?.is_playing != true)) { time in
                let playing = spotify.now?.is_playing == true
                let position = Double(spotify.now?.progress_ms ?? 0) / 1000
                    + (playing ? max(0, time.date.timeIntervalSince(spotify.fetched)) : 0) + lyricOffset + nudge
                let current = lines.lastIndex { $0.time <= position } ?? -1
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        VStack(alignment: fromVideo ? .leading : .center, spacing: fromVideo ? 22 : 24) {
                            if lines.isEmpty { Text("Sem letra sincronizada.").foregroundStyle(.secondary) }
                            ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                                row(index, line, current: current, at: position)
                            }
                        }
                        .padding(.vertical, fromVideo ? 140 : 160)
                        .frame(maxWidth: .infinity, alignment: fromVideo ? .leading : .center)
                    }
                    .mask(LinearGradient(colors: [.clear, .black, .black, .clear], startPoint: .top, endPoint: .bottom))
                    .onChange(of: current) { _, index in
                        withAnimation(.spring(response: 0.8, dampingFraction: 0.85)) { proxy.scrollTo(max(0, index), anchor: .center) }
                    }
                }
            }
            if !lines.isEmpty {
                HStack(spacing: 16) {
                    Button("Atrasar", systemImage: "minus.circle") { nudge -= 0.3 }.labelStyle(.iconOnly)
                    Text("Sincronia \(nudge, specifier: "%+.1f") s").font(.caption).monospacedDigit()
                    Button("Adiantar", systemImage: "plus.circle") { nudge += 0.3 }.labelStyle(.iconOnly)
                }
            }
        }
        .task(id: spotify.now?.item?.uri) {
            lines = []; nudge = 0
            if let track = spotify.now?.item { lines = await spotify.lyrics(for: track) }
        }
    }

    @ViewBuilder private func row(_ index: Int, _ line: Line, current: Int, at position: Double) -> some View {
        let active = index == current
        if fromVideo {
            let far = Double(min(abs(index - current), 4))
            Text(active ? letters(index, at: position) : AttributedString(line.text.isEmpty ? "•••" : line.text))
                .font(.system(size: lyricSize + 4, weight: .heavy))
                .opacity(active ? 1 : 0.45 - far * 0.06)
                .blur(radius: active ? 0 : far * 0.7)
                .scaleEffect(active ? 1 : 0.9, anchor: .leading)
                .shadow(color: .white.opacity(active ? 0.35 : 0), radius: 10)
                .animation(.spring(response: 0.55, dampingFraction: 0.75), value: current)
                .onTapGesture { Task { await spotify.seek(line.time - lyricOffset - nudge) } }
                .id(index)
        } else {
            Group {
                if line.text.isEmpty {
                    if active { dots(index, at: position) } else { Color.clear.frame(height: 1) }
                } else {
                    Text(active ? sung(index, at: position) : AttributedString(line.text))
                }
            }
            .font(.system(size: lyricSize + 2, weight: .bold))
            .multilineTextAlignment(.center)
            .foregroundStyle(.white.opacity(active ? 1 : 0.32))
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
            .animation(.easeInOut(duration: 0.35), value: current)
            .onTapGesture { Task { await spotify.seek(line.time - lyricOffset - nudge) } }
            .id(index)
        }
    }

    private func progress(_ index: Int, at position: Double, length: Double? = nil) -> Double {
        let line = lines[index]
        let next = index + 1 < lines.count ? lines[index + 1].time : line.time + 5
        let span = max(0.3, min((next - line.time) * 0.92, length ?? next - line.time))
        return min(1, max(0, (position - line.time) / span))
    }

    /// Palavra por palavra. O tempo de cada uma é estimado pelo tamanho.
    private func sung(_ index: Int, at position: Double) -> AttributedString {
        let text = lines[index].text
        let head = progress(index, at: position, length: Double(text.count) * 0.11 + 0.6) * Double(text.count)
        var result = AttributedString()
        var start = 0
        for word in text.split(separator: " ", omittingEmptySubsequences: false) {
            var piece = AttributedString(String(word) + " ")
            piece.foregroundColor = .white.opacity(0.35 + 0.65 * min(1, max(0, (head - Double(start) + 1) / 3)))
            result += piece
            start += word.count + 1
        }
        result.characters.removeLast()
        return result
    }

    /// Cada letra acende aos poucos. O tempo dentro da linha é estimado.
    private func letters(_ index: Int, at position: Double) -> AttributedString {
        let line = lines[index]
        let next = index + 1 < lines.count ? lines[index + 1].time : line.time + 5
        let text = line.text.isEmpty ? "•••" : line.text
        let length = max(0.3, min((next - line.time) * 0.92, Double(text.count) * 0.11 + 0.6))
        let head = max(0, (position - line.time) / length) * Double(text.count + 3)
        var result = AttributedString()
        for (i, character) in text.enumerated() {
            var piece = AttributedString(String(character))
            piece.foregroundColor = .white.opacity(0.3 + 0.7 * min(1, max(0, (head - Double(i)) / 3)))
            result += piece
        }
        return result
    }

    /// Três pontos que acendem durante os trechos instrumentais.
    private func dots(_ index: Int, at position: Double) -> some View {
        let done = progress(index, at: position) * 3
        return HStack(spacing: 8) {
            ForEach(0..<3, id: \.self) { i in
                Circle().fill(.white.opacity(0.3 + 0.7 * min(1, max(0, done - Double(i))))).frame(width: 10, height: 10)
            }
        }
    }
}

struct AddToPlaylist: ViewModifier {
    @Environment(Spotify.self) private var spotify
    let track: Track
    func body(content: Content) -> some View {
        content.contextMenu {
            Menu("Adicionar à playlist", systemImage: "text.badge.plus") {
                ForEach(spotify.playlists, id: \.uri) { list in
                    Button(list.name) { Task { await spotify.edit(list.uri, "/items", method: "POST", body: ["uris": [track.uri]]) } }
                }
            }
        }
    }
}

extension View {
    func addToPlaylist(_ track: Track) -> some View { modifier(AddToPlaylist(track: track)) }
}

struct CoverViewer: View {
    let url: URL?
    @Environment(\.dismiss) private var dismiss
    @State private var drag = CGSize.zero
    var body: some View {
        Cover(url: url, radius: 14)
            .rotation3DEffect(.degrees(drag.width / 8), axis: (x: 0, y: 1, z: 0))
            .rotation3DEffect(.degrees(-drag.height / 8), axis: (x: 1, y: 0, z: 0))
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.black)
            .gesture(DragGesture().onChanged { drag = $0.translation }
                .onEnded { _ in withAnimation(.spring) { drag = .zero } })
            .overlay(alignment: .topLeading) {
                Button("Fechar", systemImage: "xmark") { dismiss() }.labelStyle(.iconOnly).font(.title2).padding(24)
            }
    }
}

struct ArtistView: View {
    @Environment(Spotify.self) private var spotify
    let item: Item
    @State private var songs: [Track] = []
    @State private var albums: [Album] = []

    var body: some View {
        List {
            VStack(spacing: 12) {
                Cover(url: item.url, radius: 100).frame(width: 200)
                Text(item.name).font(.largeTitle.bold())
                Button("Tocar", systemImage: "play.fill") { Task { await spotify.play(context: item.id) } }
                    .buttonStyle(.glassProminent)
            }.frame(maxWidth: .infinity).listRowBackground(Color.clear)
            Section("Músicas") {
                ForEach(songs, id: \.uri) { track in
                    Button { Task { await spotify.play(tracks: [track.uri]) } } label: {
                        HStack(spacing: 12) {
                            Cover(url: track.album?.images?.first?.url, radius: 6).frame(width: 44)
                            Text(track.name).lineLimit(1)
                        }
                    }.buttonStyle(.plain).listRowBackground(Color.clear).addToPlaylist(track)
                }
            }
            Section("Álbuns e singles") {
                ForEach(albums, id: \.uri) { album in
                    NavigationLink {
                        Detail(item: Item(id: album.uri, name: album.name, detail: item.name, url: album.images?.first?.url))
                    } label: {
                        HStack(spacing: 12) {
                            Cover(url: album.images?.first?.url, radius: 6).frame(width: 56)
                            Text(album.name).lineLimit(2)
                        }
                    }.listRowBackground(Color.clear)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background { Backdrop() }
        .task {
            albums = await spotify.albums(of: item.id)
            songs = await spotify.search("artist:\"\(item.name)\"").filter { $0.artists.contains { $0.uri == item.id } }
        }
    }
}

/// Calcula a posição a cada quadro, sem esperar a consulta de 3 em 3 segundos.
struct SeekBar: View {
    @Environment(Spotify.self) private var spotify
    @State private var dragged: Double?

    var body: some View {
        let playing = spotify.now?.is_playing == true
        let total = Double(max(spotify.now?.item?.duration_ms ?? 1000, 1000)) / 1000
        TimelineView(.animation(paused: !playing)) { time in
            let elapsed = playing ? max(0, time.date.timeIntervalSince(spotify.fetched)) : 0
            let position = dragged ?? min(total, Double(spotify.now?.progress_ms ?? 0) / 1000 + elapsed)
            VStack(spacing: 2) {
                Slider(value: Binding(get: { position }, set: { dragged = $0 }), in: 0...total) { editing in
                    if editing {
                        dragged = position
                    } else if let target = dragged {
                        Task { await spotify.seek(target); dragged = nil }
                    }
                }
                .sliderThumbVisibility(.hidden)
                HStack {
                    Text(clock(position))
                    Spacer()
                    Text(clock(total))
                }.font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
        }
    }

    private func clock(_ seconds: Double) -> String {
        String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60)
    }
}
