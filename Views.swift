import SwiftUI
import PhotosUI
import CoreImage
import CoreMotion
import CoreHaptics
import Translation
import NaturalLanguage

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
    @AppStorage("theme") private var theme = "glass"
    @AppStorage("palette") private var palette = "Padrão"
    private var base: Color {
        if let color = palettes[palette] { return color }
        switch theme {
        case "spotify": return Color(white: 0.07)
        case "apple": return .black
        default: return Color(red: 0.21, green: 0.2, blue: 0.25)
        }
    }
    @AppStorage("coverColors") private var coverColors = false
    @AppStorage("coverHue") private var hue = 0.0
    @AppStorage("coverSat") private var sat = 0.0
    var body: some View {
        ZStack {
            base
            if theme == "spotify" {
                LinearGradient(colors: [.white.opacity(0.08), .clear], startPoint: .top, endPoint: .center)
            }
            if theme == "glass" && blurArt {
                AsyncImage(url: spotify.now?.item?.album?.images?.first?.url) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
                    .blur(radius: blur).opacity(strength)
            }
            if coverColors {
                LinearGradient(colors: [coverColor(hue, sat, 0.45).opacity(0.7), .clear], startPoint: .top, endPoint: .bottom)
            }
        }.ignoresSafeArea()
        .animation(.smooth(duration: 0.8), value: hue)
    }
}

let palettes: [String: Color] = [
    "Oceano": Color(red: 0.03, green: 0.13, blue: 0.22),
    "Floresta": Color(red: 0.05, green: 0.16, blue: 0.11),
    "Vinho": Color(red: 0.2, green: 0.04, blue: 0.09),
    "Uva": Color(red: 0.13, green: 0.07, blue: 0.22)
]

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
    @Namespace private var space
    @State private var filter = "Tudo"
    @State private var profile = false
    @AppStorage("accent") private var accent = "Rosa"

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
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(["Tudo", "Música", "Podcasts"], id: \.self) { name in
                                Button(name) { withAnimation(.snappy) { filter = name } }
                                    .font(.subheadline.bold())
                                    .padding(.horizontal, 16).padding(.vertical, 8)
                                    .foregroundStyle(filter == name ? .black : .white)
                                    .background(filter == name ? (accentColors[accent] ?? .pink) : Color.white.opacity(0.1), in: .capsule)
                            }
                            if !spotify.albums.isEmpty {
                                Button { surprise() } label: { chip("Me surpreenda", "dice") }
                            }
                            NavigationLink { Shelf() } label: { chip("Estante de discos", "square.stack.3d.down.right") }
                            NavigationLink { TimeMachine() } label: { chip("Máquina do tempo", "clock.arrow.circlepath") }
                            NavigationLink { Radar() } label: { chip("Lançamentos", "dot.radiowaves.left.and.right") }
                            NavigationLink { OnThisDay() } label: { chip("Neste dia", "calendar") }
                        }.padding(.horizontal)
                    }.buttonStyle(Bounce())
                    if let m = spotify.message { Text(m).padding(.horizontal) }
                    switch filter {
                    case "Podcasts": HomePodcasts()
                    default:
                        quickGrid
                        if filter == "Tudo" {
                            shelf("Voltar a ouvir", spotify.recent.compactMap { t in
                                t.album.map { Item(id: $0.uri, name: $0.name, detail: t.artists.first?.name ?? "", url: $0.images?.first?.url) }
                            })
                            shelf("Seus artistas", spotify.artists.map { Item(id: $0.uri, name: $0.name, detail: "Artista", url: $0.images?.first?.url, round: true) })
                        }
                        shelf("Seus álbuns", albums)
                        shelf("Suas playlists", playlists)
                    }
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

    private func chip(_ name: String, _ icon: String) -> some View {
        Label(name, systemImage: icon)
            .font(.subheadline.bold()).foregroundStyle(.white)
            .padding(.horizontal, 16).padding(.vertical, 8)
            .background(Color.white.opacity(0.1), in: .capsule)
    }

    /// Sorteia um álbum salvo, evitando o que já está tocando.
    private func surprise() {
        let current = spotify.now?.item?.album?.uri
        guard let album = spotify.albums.filter({ $0.uri != current }).randomElement() ?? spotify.albums.first else { return }
        Task { await spotify.play(context: album.uri) }
    }

    private var quickGrid: some View {
        let source = Array(albums.prefix(4)) + Array(playlists.prefix(4))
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
                            NavigationLink { ArtistView(item: item).navigationTransition(.zoom(sourceID: title + item.id, in: space)) } label: {
                                card(item).matchedTransitionSource(id: title + item.id, in: space)
                            }.buttonStyle(Press())
                        } else {
                            NavigationLink { Detail(item: item).navigationTransition(.zoom(sourceID: title + item.id, in: space)) } label: {
                                card(item).matchedTransitionSource(id: title + item.id, in: space)
                            }.buttonStyle(Press())
                        }
                    }
                }.padding(.horizontal)
            }
        }
    }
}

struct Profile: View {
    var page: String? = nil
    @AppStorage("vinyl") private var vinyl = false
    @AppStorage("shake") private var shake = false
    @AppStorage("likeIcon") private var likeIcon = "heart.fill"
    @AppStorage("likeColor") private var likeColor = "Degradê"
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
    @AppStorage("lyricStyle") private var lyricStyle = "apple"
    @AppStorage("theme") private var theme = "glass"
    @AppStorage("palette") private var palette = "Padrão"
    @Environment(\.openURL) private var openURL

    /// Cada tema ajusta destaque, cantos e estilo das letras. Depois dá para mudar um a um.
    private func apply(_ name: String) {
        theme = name
        palette = "Padrão"
        switch name {
        case "spotify": accent = "Verde"; corner = 6; lyricStyle = "nova"
        case "apple": accent = "Vermelho"; corner = 12; lyricStyle = "apple"
        default: accent = "Rosa"; corner = 18; lyricStyle = "apple"; blurArt = true
        }
    }

    @AppStorage("coverColors") private var coverColors = false
    var body: some View {
        Form {
            switch page {
            case "Temas": themes
            case "Aparência": appearance
            case "Letras": lyrics
            case "Reprodução": playback
            case "Áudio": audio
            case "Tela e armazenamento": storage
            default: menu
            }
            if let m = spotify.message { Text(m).font(.footnote) }
        }
        .scrollContentBackground(.hidden)
        .background { Backdrop() }
        .navigationTitle(page ?? "Configurações")
    }

    @ViewBuilder private var menu: some View {
        Section {
            HStack(spacing: 16) {
                Cover(url: spotify.me?.images?.first?.url, radius: 36).frame(width: 72)
                Text(spotify.me?.display_name ?? "Sua conta").font(.title2.bold())
            }
            Button("Mudar foto e nome no Spotify") { open() }
        }
        Section {
            NavigationLink { Stats() } label: { Label("Estatísticas", systemImage: "chart.bar") }
            link("Temas", "paintpalette")
            link("Aparência", "slider.horizontal.3")
            link("Letras", "quote.bubble")
            link("Reprodução", "play.circle")
            link("Áudio", "hifispeaker")
            link("Tela e armazenamento", "iphone")
        }
        ModesSection()
        Section { Button("Sair", role: .destructive) { spotify.logout() } }
    }

    private func link(_ name: String, _ icon: String) -> some View {
        NavigationLink { Profile(page: name) } label: { Label(name, systemImage: icon) }
    }

    private func open() {
        if let url = URL(string: "spotify:") { openURL(url) }
    }

    @ViewBuilder private var themes: some View {
        Section {
            Toggle("Cores pela capa", isOn: $coverColors)
        } footer: { Text("Botões, barra e fundo mudam de cor conforme a música.") }
        Section("Tema") {
            Picker("Tema", selection: Binding(get: { theme }, set: apply)) {
                Text("Spotify").tag("spotify")
                Text("Liquid Glass").tag("glass")
                Text("Apple Music").tag("apple")
            }.pickerStyle(.inline).labelsHidden()
        }
        Section("Cores") {
            Picker("Cor de fundo", selection: $palette) {
                Text("Padrão").tag("Padrão")
                ForEach(palettes.keys.sorted(), id: \.self) { Text($0).tag($0) }
            }
            Picker("Cor de destaque", selection: $accent) {
                ForEach(accentColors.keys.sorted(), id: \.self) { Text($0).tag($0) }
            }
        }
    }

    @ViewBuilder private var appearance: some View {
        Section("Fundo") {
            Toggle("Capa desfocada no fundo (Liquid Glass)", isOn: $blurArt)
            LabeledContent("Desfoque") { Slider(value: $blur, in: 10...140) }
            LabeledContent("Intensidade") { Slider(value: $strength, in: 0.05...0.8) }
        }
        Section("Curtida com dois toques") {
            Picker("Símbolo", selection: $likeIcon) {
                ForEach(likeIcons, id: \.name) { Label($0.name, systemImage: $0.symbol).tag($0.symbol) }
            }
            Picker("Cor", selection: $likeColor) {
                Text("Degradê").tag("Degradê")
                Text("Cor da capa").tag("Capa")
                Text("Branco").tag("Branco")
                ForEach(accentColors.keys.sorted(), id: \.self) { Text($0).tag($0) }
            }
        }
        Section {
            Toggle("Capa como disco de vinil", isOn: $vinyl)
        } header: { Text("Player") } footer: { Text("O disco gira enquanto a música toca.") }
        Section("Layout") {
            LabeledContent("Cantos") { Slider(value: $corner, in: 0...24) }
            Toggle("Biblioteca em grade", isOn: $grid)
        }
    }

    @ViewBuilder private var lyrics: some View {
        Section("Estilo") {
            Picker("Estilo", selection: $lyricStyle) {
                Text("Apple Music").tag("apple")
                Text("Nova (centralizada)").tag("nova")
                Text("Karaokê (letra por letra)").tag("karaoke")
            }.pickerStyle(.inline).labelsHidden()
        }
        Section("Ajustes") {
            LabeledContent("Tamanho") { Slider(value: $lyricSize, in: 16...34, step: 2) }
            Stepper("Ajuste de tempo: \(lyricOffset, specifier: "%+.1f") s", value: $lyricOffset, in: -5...5, step: 0.5)
        }
    }

    @ViewBuilder private var playback: some View {
        Section {
            Toggle("Aleatório", isOn: Binding(
                get: { spotify.now?.shuffle_state ?? false },
                set: { _ in Task { await spotify.toggleShuffle() } }))
            Picker("Repetir", selection: Binding(
                get: { spotify.now?.repeat_state ?? "off" },
                set: { mode in Task { await spotify.setting("/repeat?state=\(mode)") } })) {
                Text("Não").tag("off"); Text("Tudo").tag("context"); Text("Uma").tag("track")
            }
        }
        Section {
            Toggle("Sacudir para pular a música", isOn: $shake)
        } footer: { Text("Funciona com o Spot aberto na tela.") }
        Section("Tocar em") {
            ForEach(spotify.devices, id: \.id) { device in
                Button {
                    if let id = device.id { Task { await spotify.setting("", body: ["device_ids": [id]]) } }
                } label: {
                    Label(device.name, systemImage: device.is_active ? "speaker.wave.2.fill" : "hifispeaker")
                }
            }
        }
        .task { await spotify.loadDevices() }
    }

    @ViewBuilder private var audio: some View {
        Section {
            Button("Abrir o Spotify") { open() }
        } header: { Text("Qualidade, equalizador e crossfade") } footer: {
            Text("O som sai pelo app do Spotify, então esses ajustes são feitos lá: toque na sua foto e abra as Configurações.")
        }
    }

    @ViewBuilder private var storage: some View {
        Section {
            Toggle("Manter a tela ligada", isOn: $awake)
            Button("Limpar cache de capas") { URLCache.shared.removeAllCachedResponses() }
        }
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
            Text(target == nil ? "Buscar" : "Adicionar músicas").font(.largeTitle.bold())
            Spacer()
        }
    }

    private var field: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Artistas, músicas e mais", text: $text)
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
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
            ForEach(categories, id: \.0) { name, color in
                Button {
                    text = name
                    if target == nil { filter = "Playlists" }
                } label: { tile(name, color) }
                .buttonStyle(PressStyle())
            }
        }
    }

    private func tile(_ name: String, _ color: Color) -> some View {
        color
            .frame(height: 108)
            .overlay {
                AsyncImage(url: spotify.covers[name]) {
                    $0.resizable().scaledToFill().grayscale(1).blendMode(.multiply)
                } placeholder: { Color.clear }
                .allowsHitTesting(false)
            }
            .overlay(alignment: .bottomLeading) {
                Text(name).font(.headline.bold()).foregroundStyle(.white)
                    .shadow(radius: 4).padding(12)
            }
            .clipShape(.rect(cornerRadius: 18))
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

let accentColors: [String: Color] = ["Rosa": .pink, "Verde": .green, "Azul": .blue, "Roxo": .purple, "Laranja": .orange, "Vermelho": .red]

struct Library: View {
    @Environment(Spotify.self) private var spotify
    @AppStorage("grid") private var grid = false
    @AppStorage("mixed") private var mixed = ""
    @AppStorage("pinned") private var pinned = ""
    private var pins: [String] { pinned.split(separator: "\n").map(String.init) }
    private func togglePin(_ id: String) {
        pinned = (pins.contains(id) ? pins.filter { $0 != id } : pins + [id]).joined(separator: "\n")
    }
    private var items: [Item] {
        let all = sortedItems
        return all.filter { pins.contains($0.id) } + all.filter { !pins.contains($0.id) }
    }
    private func isMixed(_ id: String) -> Bool { mixed.split(separator: "\n").contains { $0 == id } }
    private func toggleMixed(_ id: String) {
        var list = mixed.split(separator: "\n").map(String.init)
        if list.contains(id) { list.removeAll { $0 == id } } else { list.append(id) }
        mixed = list.joined(separator: "\n")
    }
    @State private var filter = ""
    @State private var order = "Recentes"
    @State private var text = ""
    @State private var creating = false

    private var sortedItems: [Item] {
        var all: [Item] = []
        if filter == "" || filter == "Playlists" || filter == "Salvas" {
            let lists = spotify.playlists.filter { filter == "" || spotify.owns($0.uri) == (filter == "Playlists") }
            all += lists.map { Item(id: $0.uri, name: $0.name, detail: (spotify.owns($0.uri) ? "Playlist • " : "Salva • ") + ($0.owner?.display_name ?? ""), url: $0.images?.first?.url) }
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
                        ForEach(["Playlists", "Salvas", "Álbuns", "Artistas"], id: \.self) { name in
                            Button(name) { filter = filter == name ? "" : name }
                                .font(.subheadline.bold())
                                .padding(.horizontal, 12).padding(.vertical, 8)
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
                                    .contextMenu {
                                        Button(pins.contains(item.id) ? "Desafixar" : "Fixar na biblioteca",
                                               systemImage: pins.contains(item.id) ? "pin.slash" : "pin") { togglePin(item.id) }
                                        if item.id.contains(":playlist:") {
                                            Button(isMixed(item.id) ? "Tirar selo de mixada" : "Marcar como mixada", systemImage: "slider.vertical.3") { toggleMixed(item.id) }
                                        }
                                    }
                            }
                        }
                    }
                }.padding(.horizontal)
            }
            .background { Backdrop() }
            .navigationTitle("Sua Biblioteca")
            .searchable(text: $text, prompt: "Buscar na biblioteca")
            .toolbar { Button("Criar playlist", systemImage: "plus") { creating = true } }
            .sheet(isPresented: $creating) {
                NewPlaylist(suggestion: "Minha playlist #\(spotify.playlists.filter { spotify.owns($0.uri) }.count + 1)")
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
                if let item, isMixed(item.id) { MixedBadge() }
                if let item, pins.contains(item.id) {
                    Label("Fixada", systemImage: "pin.fill").font(.caption2).foregroundStyle(.secondary)
                }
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
                    spotify.preview(track)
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
                .buttonStyle(PressStyle()).listRowBackground(Color.clear).listRowSeparator(.hidden)
                .addToPlaylist(track)
                .swipeToQueue(track)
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
    @State private var drag: CGFloat = 0
    @State private var skips = 0
    var body: some View {
        HStack(spacing: 12) {
            Cover(url: spotify.now?.item?.album?.images?.first?.url, radius: 6).frame(width: 32)
            VStack(alignment: .leading, spacing: 0) {
                Text(spotify.now?.item?.name ?? "Nada tocando").font(.subheadline.bold()).lineLimit(1)
                    .contentTransition(.opacity).animation(.smooth, value: spotify.now?.item?.uri)
                if let track = spotify.now?.item {
                    Text(track.artists.map(\.name).joined(separator: ", ")).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer()
            Button(spotify.now?.is_playing == true ? "Pausar" : "Tocar",
                   systemImage: spotify.now?.is_playing == true ? "pause.fill" : "play.fill") {
                Task { await spotify.togglePlay() }
            }.labelStyle(.iconOnly).buttonStyle(Bounce()).contentTransition(.symbolEffect(.replace))
        }
        .padding(.horizontal)
        .contentShape(.rect)
        .offset(x: drag)
        // Arrastar para a esquerda pula; para a direita volta.
        .gesture(DragGesture(minimumDistance: 20)
            .onChanged { drag = $0.translation.width / 3 }
            .onEnded { value in
                withAnimation(.snappy) { drag = 0 }
                let x = value.translation.width
                guard abs(x) > 60, abs(x) > abs(value.translation.height) else { return }
                skips += 1
                Task { if x < 0 { await spotify.command("next") } else { await spotify.previous() } }
            })
        .sensoryFeedback(.impact, trigger: skips)
    }
}

/// Cor média de uma capa ou foto.
func averageColor(_ url: URL) async -> UIColor? {
    guard let (data, _) = try? await URLSession.shared.data(from: url), let image = CIImage(data: data),
          let filter = CIFilter(name: "CIAreaAverage", parameters: [kCIInputImageKey: image, kCIInputExtentKey: CIVector(cgRect: image.extent)]),
          let output = filter.outputImage else { return nil }
    var pixel = [UInt8](repeating: 0, count: 4)
    CIContext().render(output, toBitmap: &pixel, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                       format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
    return UIColor(red: CGFloat(pixel[0]) / 255, green: CGFloat(pixel[1]) / 255, blue: CGFloat(pixel[2]) / 255, alpha: 1)
}

struct NowPlaying: View {
    @Environment(Spotify.self) private var spotify
    @State private var likes = 0
    @State private var tapped = CGPoint.zero

    /// Só curte: tocar duas vezes de novo não remove.
    private func like() {
        guard let uri = spotify.now?.item?.uri else { return }
        Task {
            guard await spotify.setSaved(uri, true), spotify.now?.item?.uri == uri else { return }
            saved = true
            likes += 1
        }
    }
    @Environment(\.dismiss) private var dismiss
    @State private var zoom = false
    @State private var fullLyrics = false
    @State private var showQueue = false
    @State private var artist: Item?
    @State private var lines: [Line] = []
    @State private var saved = false
    @State private var info: TopArtist?
    @State private var following = false
    @State private var tone = Color(white: 0.25)
    @State private var upNext: Track?
    @State private var shared: Track?
    @State private var bpm: Int?
    @State private var compact = false
    @State private var back = 0
    @State private var wide = false
    @State private var forward = 0
    @State private var haptics: CHHapticEngine?

    @AppStorage("accent") private var accent = "Rosa"
    @AppStorage("bpmHaptics") private var bpmHaptics = false
    @AppStorage("coverColors") private var coverColors = false
    @AppStorage("coverHue") private var hue = 0.0
    @AppStorage("coverSat") private var sat = 0.0
    private var tint: Color { accentColors[accent] ?? .pink }
    private var track: Track? { spotify.now?.item }
    private var art: URL? { track?.album?.images?.first?.url }
    private var playing: Bool { spotify.now?.is_playing == true }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 20) {
                topBar
                PlayerArt(url: art, radius: 22)
                    .id(track?.uri)
                    .transition(.push(from: .trailing))
                    .scaleEffect(playing ? 1 : 0.86)
                    .animation(.spring(response: 0.5, dampingFraction: 0.7), value: playing)
                    .animation(.spring(response: 0.6, dampingFraction: 0.85), value: track?.uri)
                    .onTapGesture(count: 2, coordinateSpace: .local) { point in tapped = point; like() }
                    .onTapGesture { zoom = true }
                    .overlay { LikeBurst(trigger: likes, point: tapped) }
                    .sensoryFeedback(.success, trigger: likes)
                    .shadow(radius: 24, y: 12)
                    .padding(.vertical, 12)
                titleRow
                    .id(track?.uri)
                    .transition(.push(from: .trailing))
                    .animation(.spring(response: 0.6, dampingFraction: 0.85), value: track?.uri)
                currentLine
                SeekBar()
                controls
                bottomRow
                if let m = spotify.message { Text(m).font(.footnote) }
                if track != nil { creditsCard }
                if let upNext { nextSection(upNext) }
                if info != nil { aboutCard }
            }
            .padding(.horizontal, 24).padding(.bottom, 30)
        }
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 520 } action: { _, value in
            withAnimation(.easeInOut(duration: 0.2)) { compact = value }
        }
        .overlay(alignment: .top) { if compact { compactBar } }
        .background {
            ZStack {
                Color(white: 0.09)
                LinearGradient(colors: [tone.opacity(0.45), .clear], startPoint: .top, endPoint: .center)
            }.ignoresSafeArea()
        }
        .foregroundStyle(.white).tint(coverColors ? coverColor(hue, sat, 1) : .white)
        .fullScreenCover(isPresented: $zoom) { CoverViewer(url: art) }
        .sheet(isPresented: $fullLyrics) { LyricsScreen(saved: $saved) }
        .sheet(isPresented: Binding(get: { shared != nil }, set: { if !$0 { shared = nil } })) {
            if let shared { SongCard(track: shared) }
        }
        .sheet(isPresented: $showQueue) { QueueView() }
        .sheet(item: $artist) { item in NavigationStack { ArtistView(item: item) } }
        .task(id: track?.uri) { await loadTrack() }
        .task(id: track?.artists.first?.uri) {
            info = nil; following = false
            guard let uri = track?.artists.first?.uri else { return }
            let found = await spotify.artist(uri)
            let follows = await spotify.isSaved(uri)
            if Task.isCancelled { return }
            info = found; following = follows
        }
        .task(id: art) {
            guard let art, let color = await averageColor(art), !Task.isCancelled else { return }
            var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            color.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
            withAnimation {
                tone = Color(hue: h, saturation: s, brightness: min(b, 0.5))
            }
        }
        .task(id: pulseKey) { await pulse() }
    }

    /// Muda sempre que o pulso precisa parar ou recomeçar num ritmo diferente.
    private var pulseKey: String { "\(bpmHaptics)-\(playing)-\(bpm ?? 0)-\(track?.uri ?? "")" }

    /// Uma batida leve a cada tempo da música, enquanto ela toca.
    private func pulse() async {
        guard bpmHaptics, playing, let bpm, bpm > 0,
              CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        let engine = haptics ?? (try? CHHapticEngine())
        guard let engine else { return }
        haptics = engine
        try? await engine.start()
        let interval = 60 / Double(bpm)
        while !Task.isCancelled {
            let tap = CHHapticEvent(eventType: .hapticTransient, parameters: [
                .init(parameterID: .hapticIntensity, value: 0.45),
                .init(parameterID: .hapticSharpness, value: 0.3)
            ], relativeTime: 0)
            if let pattern = try? CHHapticPattern(events: [tap], parameters: []),
               let player = try? engine.makePlayer(with: pattern) {
                try? player.start(atTime: CHHapticTimeImmediate)
            }
            try? await Task.sleep(for: .seconds(interval))
        }
    }

    private func loadTrack() async {
        lines = []; saved = false; upNext = nil; bpm = nil
        guard let track else { return }
        let liked = await spotify.isSaved(track.uri)
        if Task.isCancelled { return }
        saved = liked
        let found = await spotify.lyrics(for: track)
        if Task.isCancelled { return }
        lines = found
        let tempo = await spotify.bpm(for: track)
        if Task.isCancelled { return }
        bpm = tempo
        let next = await spotify.queue().first
        if !Task.isCancelled { upNext = next }
    }

    private func position(at date: Date) -> Double {
        spotify.position(at: date) + UserDefaults.standard.double(forKey: "lyricOffset")
            + UserDefaults.standard.double(forKey: "nudge." + (track?.uri ?? ""))
    }

    private func openArtist() {
        guard let first = track?.artists.first, let uri = first.uri else { return }
        artist = Item(id: uri, name: first.name, detail: "Artista", url: info?.images?.first?.url, round: true)
    }

    private var topBar: some View {
        HStack {
            Button("Fechar", systemImage: "chevron.down") { dismiss() }
            Spacer()
            Menu {
                if let track {
                    Menu("Adicionar à playlist", systemImage: "text.badge.plus") {
                        ForEach(spotify.playlists, id: \.uri) { list in
                            Button(list.name) { Task { await spotify.edit(list.uri, "/items", method: "POST", body: ["uris": [track.uri]]) } }
                        }
                    }
                    Button("Ver artista", systemImage: "person") { openArtist() }
                    Button("Cartão para stories", systemImage: "photo.on.rectangle") { shared = track }
                }
            } label: { Image(systemName: "ellipsis").frame(width: 32, height: 32) }
        }
        .labelStyle(.iconOnly).font(.title3.bold()).padding(.top, 16)
    }

    private var currentLine: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { time in
            let now = position(at: time.date)
            let index = lines.lastIndex { $0.time <= now } ?? -1
            let text = index < 0 ? "" : lines[index].text.isEmpty ? "•••" : lines[index].text
            ZStack(alignment: .topLeading) {
                Text(text)
                    .font(.headline).lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .id(index)
                    .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity),
                                            removal: .move(edge: .top).combined(with: .opacity)))
            }
            .frame(height: 46, alignment: .top)
            .clipped()
            .animation(.spring(response: 0.45, dampingFraction: 0.85), value: index)
        }
    }

    private var titleRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(track?.name ?? "Nada tocando").font(.title2.bold()).lineLimit(1)
                HStack(spacing: 6) {
                    if track?.explicit == true { Image(systemName: "e.square.fill") }
                    Button(track?.artists.map(\.name).joined(separator: ", ") ?? "") { openArtist() }.lineLimit(1)
                }.foregroundStyle(.white.opacity(0.6))
            }
            Spacer()
            if let bpm {
                Text("\(bpm) BPM").font(.caption.bold()).padding(.horizontal, 8).padding(.vertical, 4)
                    .background(.white.opacity(0.14), in: .capsule)
            }
            Button(saved ? "Remover das curtidas" : "Curtir", systemImage: saved ? "heart.fill" : "heart") {
                guard let uri = track?.uri else { return }
                let wanted = !saved
                saved = wanted
                Task { if await !spotify.setSaved(uri, wanted), track?.uri == uri { saved = !wanted } }
            }
            .labelStyle(.iconOnly).font(.title2).foregroundStyle(saved ? tint : .white)
            .buttonStyle(Bounce()).contentTransition(.symbolEffect(.replace))
            .symbolEffect(.bounce, value: saved)
        }
    }

    private var controls: some View {
        let shuffle = spotify.now?.shuffle_state == true
        let mode = spotify.now?.repeat_state ?? "off"
        return HStack {
            Button("Aleatório", systemImage: "shuffle") { Task { await spotify.toggleShuffle() } }
                .font(.title3).foregroundStyle(shuffle ? tint : .white)
                .symbolEffect(.bounce, value: shuffle)
            Spacer()
            Button("Anterior", systemImage: "backward.end.fill") { back += 1; Task { await spotify.previous() } }
                .font(.title).foregroundStyle(tint).symbolEffect(.bounce, value: back)
            Spacer()
            Button { Task { await spotify.togglePlay() } } label: {
                Image(systemName: playing ? "pause.fill" : "play.fill").font(.title).foregroundStyle(.black)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 68, height: 68).background(tint, in: .circle)
            }.accessibilityLabel(playing ? "Pausar" : "Tocar")
            Spacer()
            Button("Próxima", systemImage: "forward.end.fill") { forward += 1; Task { await spotify.command("next") } }
                .font(.title).foregroundStyle(tint).symbolEffect(.bounce, value: forward)
            Spacer()
            Button("Repetir", systemImage: mode == "track" ? "repeat.1" : "repeat") { Task { await spotify.cycleRepeat() } }
                .font(.title3).foregroundStyle(mode == "off" ? .white : tint)
                .contentTransition(.symbolEffect(.replace))
        }
        .labelStyle(.iconOnly).buttonStyle(Bounce())
        .animation(.snappy, value: playing).animation(.snappy, value: shuffle).animation(.snappy, value: mode)
        .sensoryFeedback(.impact(weight: .light), trigger: playing)
    }

    private var bottomRow: some View {
        HStack(spacing: 28) {
            Menu {
                ForEach(spotify.devices, id: \.id) { device in
                    Button(device.name, systemImage: device.is_active ? "checkmark" : "hifispeaker") {
                        guard let id = device.id else { return }
                        Task { await spotify.setting("", body: ["device_ids": [id]]) }
                    }
                }
                Button("Atualizar lista", systemImage: "arrow.clockwise") { Task { await spotify.loadDevices() } }
            } label: { Image(systemName: "hifispeaker.and.homepod") }
            Spacer()
            Button("Tela cheia deitada", systemImage: "rectangle.landscape.rotate") { wide = true }
                .labelStyle(.iconOnly)
                .fullScreenCover(isPresented: $wide) { LandscapePlayer() }
            Button("Letra", systemImage: "music.mic") { fullLyrics = true }.labelStyle(.iconOnly).disabled(lines.isEmpty)
            if let id = track?.uri.split(separator: ":").last, let url = URL(string: "https://open.spotify.com/track/\(id)") {
                ShareLink(item: url) { Image(systemName: "square.and.arrow.up") }
            }
            Button("Fila", systemImage: "list.bullet") { showQueue = true }.labelStyle(.iconOnly)
        }
        .font(.title3).buttonStyle(Bounce())
        .task { await spotify.loadDevices() }
    }

    private func nextSection(_ next: Track) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("A seguir").font(.title3.bold())
            Button { showQueue = true } label: {
                HStack(spacing: 14) {
                    Cover(url: next.album?.images?.first?.url, radius: 10).frame(width: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(next.name).font(.subheadline.bold()).lineLimit(1)
                        Text(next.artists.map(\.name).joined(separator: ", ")).font(.footnote).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }.contentShape(.rect)
            }.buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Sobre o artista").font(.title3.bold())
            HStack(spacing: 14) {
                Button { openArtist() } label: {
                    HStack(spacing: 14) {
                        Cover(url: info?.images?.first?.url, radius: 30).frame(width: 60)
                        Text(info?.name ?? "").font(.headline)
                    }
                }.buttonStyle(.plain)
                Spacer()
                followButton
            }
        }
    }

    private var followButton: some View {
        Button(following ? "Seguindo" : "Seguir") {
            guard let uri = track?.artists.first?.uri else { return }
            let wanted = !following
            Task { if await spotify.setSaved(uri, wanted), track?.artists.first?.uri == uri { following = wanted } }
        }
        .font(.footnote.bold())
        .padding(.horizontal, 16).padding(.vertical, 8)
        .overlay { Capsule().stroke(.white.opacity(0.4)) }
        .buttonStyle(.plain)
    }

    private var creditsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Créditos").font(.headline)
            ForEach(Array((track?.artists ?? []).enumerated()), id: \.offset) { index, person in
                VStack(alignment: .leading) {
                    Text(person.name).bold()
                    Text(index == 0 ? "Artista principal" : "Participação").font(.footnote).foregroundStyle(.white.opacity(0.6))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var compactBar: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(track?.name ?? "").font(.subheadline.bold()).lineLimit(1)
                Text(track?.artists.first?.name ?? "").font(.footnote).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
            }
            Spacer()
            Button(playing ? "Pausar" : "Tocar", systemImage: playing ? "pause.fill" : "play.fill") {
                Task { await spotify.togglePlay() }
            }.labelStyle(.iconOnly).font(.title2).buttonStyle(.plain)
        }
        .padding(.horizontal, 24).padding(.vertical, 12)
        .background(tone)
    }
}

struct LyricsScreen: View {
    @Environment(Spotify.self) private var spotify
    @Binding var saved: Bool
    @State private var card: String?
    @State private var showQueue = false
    @State private var translate = false

    var body: some View {
        let track = spotify.now?.item
        let art = track?.album?.images?.first?.url
        let playing = spotify.now?.is_playing == true
        VStack(spacing: 18) {
            HStack(spacing: 14) {
                Cover(url: art, radius: 12).frame(width: 64)
                VStack(alignment: .leading) {
                    Text(track?.name ?? "").font(.headline).lineLimit(1)
                    Text(track?.artists.map(\.name).joined(separator: ", ") ?? "").foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                }
                Spacer()
                Button(saved ? "Remover das curtidas" : "Curtir", systemImage: saved ? "star.fill" : "star") {
                    guard let uri = track?.uri else { return }
                    let wanted = !saved
                    Task { if await spotify.setSaved(uri, wanted), spotify.now?.item?.uri == uri { saved = wanted } }
                }.labelStyle(.iconOnly).font(.title2)
                if let track {
                    Button("Compartilhar trecho", systemImage: "square.and.arrow.up") { card = track.uri }
                        .labelStyle(.iconOnly).font(.title2)
                        .sheet(isPresented: Binding(get: { card != nil }, set: { if !$0 { card = nil } })) { LyricCard(track: track) }
                }
            }
            LyricsView(translate: translate)
                .overlay(alignment: .bottomLeading) {
                    Button(translate ? "Esconder tradução" : "Traduzir letra", systemImage: "translate") {
                        withAnimation { translate.toggle() }
                    }
                    .labelStyle(.iconOnly).font(.title3)
                    .foregroundStyle(translate ? .black : .white)
                    .frame(width: 44, height: 44)
                    .background(translate ? Color.white : Color.white.opacity(0.18), in: .circle)
                }
            SeekBar(flat: true)
            HStack {
                Spacer()
                Button("Anterior", systemImage: "backward.fill") { Task { await spotify.previous() } }
                Spacer()
                Button(playing ? "Pausar" : "Tocar", systemImage: playing ? "pause.fill" : "play.fill") {
                    Task { await spotify.togglePlay() }
                }.font(.system(size: 44))
                Spacer()
                Button("Próxima", systemImage: "forward.fill") { Task { await spotify.command("next") } }
                Spacer()
            }.labelStyle(.iconOnly).font(.system(size: 30))
            Button("Fila", systemImage: "list.bullet") { showQueue = true }.labelStyle(.iconOnly).font(.title2)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white).tint(.white)
        .padding(.horizontal, 28).padding(.top, 28).padding(.bottom, 12)
        .background {
            ZStack {
                Color.black
                AsyncImage(url: art) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
                    .blur(radius: 80).opacity(0.65)
                Color.black.opacity(0.2)
            }.ignoresSafeArea()
        }
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $showQueue) { QueueView() }
    }
}

struct QueueView: View {
    @Environment(Spotify.self) private var spotify
    @AppStorage("accent") private var accent = "Rosa"
    @State private var tracks: [Track]?
    var body: some View {
        NavigationStack {
            List {
                if let current = spotify.now?.item {
                    Section("Tocando agora") { row(current, playing: true) }
                }
                Section(tracks.map { "Na fila • \($0.count)" } ?? "Na fila") {
                    if tracks == nil { ProgressView() }
                    else if tracks?.isEmpty == true { Text("Nada na fila.") }
                    ForEach(Array((tracks ?? []).enumerated()), id: \.offset) { _, track in row(track) }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background { Backdrop() }
            .navigationTitle("A seguir")
            .task(id: spotify.now?.item?.uri) { tracks = await spotify.queue() }
        }
    }

    private func row(_ track: Track, playing: Bool = false) -> some View {
        let tint = accentColors[accent] ?? .pink
        return HStack(spacing: 12) {
            Cover(url: track.album?.images?.first?.url, radius: 8).frame(width: 52)
            VStack(alignment: .leading, spacing: 2) {
                Text(track.name).bold().lineLimit(1).foregroundStyle(playing ? tint : Color.primary)
                Text(track.artists.map(\.name).joined(separator: ", ")).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                Text(track.album?.name ?? "").font(.caption2).foregroundStyle(.tertiary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if playing {
                Image(systemName: "waveform").foregroundStyle(tint)
                    .symbolEffect(.variableColor.iterative, isActive: spotify.now?.is_playing == true)
            } else {
                Text(String(format: "%d:%02d", track.duration_ms / 60000, track.duration_ms / 1000 % 60))
                    .font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
        }
        .listRowBackground(Color.clear).listRowSeparator(.hidden)
    }
}

struct Detail: View {
    @Environment(Spotify.self) private var spotify
    @Environment(\.openURL) private var openURL
    @AppStorage("accent") private var accent = "Rosa"
    @AppStorage("mixed") private var mixed = ""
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
    @State private var picking = false
    @State private var deleting = false
    @State private var editMode: EditMode = .inactive
    @Environment(\.dismiss) private var dismiss
    private var link: URL {
        URL(string: "https://open.spotify.com/" + item.id.split(separator: ":").dropFirst().joined(separator: "/"))!
    }
    private var summary: String {
        guard let tracks else { return "" }
        let minutes = tracks.reduce(0) { $0 + $1.duration_ms } / 60000
        let time = minutes < 60 ? "\(minutes) min" : "\(minutes / 60) h \(minutes % 60) min"
        return "\(tracks.count) \(tracks.count == 1 ? "música" : "músicas"), \(time)"
    }
    private var editable: Bool { item.id.contains(":playlist:") && spotify.owns(item.id) }

    var body: some View {
        List {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 16) {
                    Cover(url: item.url, radius: 10).frame(width: 130)
                        .onTapGesture { zoom = true }
                        .fullScreenCover(isPresented: $zoom) { CoverViewer(url: item.url) }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(title ?? item.name).font(.title.bold()).lineLimit(3)
                        Text(summary).font(.subheadline).foregroundStyle(.secondary)
                        if mixed.split(separator: "\n").contains(where: { $0 == item.id }) { MixedBadge() }
                    }
                    Spacer(minLength: 0)
                }
                if let m = spotify.message { Text(m).font(.footnote) }
                HStack(spacing: 22) {
                    Button { Task { await spotify.play(context: item.id) } } label: {
                        Image(systemName: "play.fill").font(.title2).foregroundStyle(.black)
                            .frame(width: 52, height: 52)
                            .background(.white, in: .circle)
                    }.accessibilityLabel("Tocar")
                    Button { shufflePlay() } label: { Image(systemName: "shuffle") }.accessibilityLabel("Aleatório")
                    Button { openInSpotify() } label: { Image(systemName: "arrow.down.circle") }
                        .accessibilityLabel("Baixar no Spotify")
                    actions
                    Spacer()
                }.buttonStyle(.borderless).font(.title2).tint(.secondary)
                Menu {
                    Picker("Classificar", selection: $sorting) {
                        ForEach(["Original", "Título", "Artista"], id: \.self) { Text($0).tag($0) }
                    }
                } label: {
                    Label(sorting == "Original" ? "Ordem original" : sorting, systemImage: "chevron.up.chevron.down")
                        .font(.subheadline.bold())
                }.buttonStyle(.glass)
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            if loading { ProgressView() }
            else if tracks == nil { Text("O Spotify não libera a lista desta playlist, mas dá para tocar.") }
            ForEach(Array(shown.enumerated()), id: \.offset) { index, track in
                Button {
                    spotify.preview(track, album: Album(uri: item.id, name: item.name, images: item.url.map { [Art(url: $0)] }, artists: nil, release_date: nil, album_type: nil, total_tracks: nil))
                    Task { await spotify.start(item.id, at: track.uri) }
                } label: {
                    HStack(spacing: 12) {
                        Group {
                            if spotify.now?.item?.uri == track.uri {
                                Image(systemName: "waveform").foregroundStyle(accentColors[accent] ?? .pink)
                                    .symbolEffect(.variableColor.iterative, isActive: spotify.now?.is_playing == true)
                                    .transition(.scale.combined(with: .opacity))
                            } else { Text("\(index + 1)").foregroundStyle(.secondary) }
                        }.frame(width: 24)
                        Cover(url: track.album?.images?.first?.url ?? item.url, radius: 6).frame(width: 44)
                        VStack(alignment: .leading) {
                            Text(track.name).lineLimit(1)
                                .foregroundStyle(spotify.now?.item?.uri == track.uri ? (accentColors[accent] ?? .pink) : Color.primary)
                            Text(track.artists.map(\.name).joined(separator: ", ")).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        Text(String(format: "%d:%02d", track.duration_ms / 60000, track.duration_ms / 1000 % 60))
                            .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(PressStyle()).listRowBackground(Color.clear)
                .addToPlaylist(track)
                .swipeToQueue(track)
            }
            .onDelete(perform: editable && query.isEmpty && sorting == "Original" ? remove : nil)
            .onMove(perform: editable && query.isEmpty && sorting == "Original" ? move : nil)
        }
        .toolbar {
            if editMode == .active { Button("OK") { editMode = .inactive } }
        }
        .environment(\.editMode, $editMode)
        .photosPicker(isPresented: $picking, selection: $picked, matching: .images)
        .alert("Apagar playlist?", isPresented: $deleting) {
            Button("Apagar", role: .destructive) {
                Task { if await spotify.setSaved(item.id, false) { await spotify.load(); dismiss() } }
            }
            Button("Cancelar", role: .cancel) {}
        } message: { Text("Ela sai da sua biblioteca.") }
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
        .animation(.smooth, value: spotify.now?.item?.uri)
        .scrollContentBackground(.hidden)
        .background { Backdrop() }
        .task { tracks = await spotify.tracks(of: item.id); loading = false }
    }

    private var actions: some View {
        Menu {
            Button("Tocar", systemImage: "play") { Task { await spotify.play(context: item.id) } }
            Button("Abrir no Spotify", systemImage: "arrow.up.forward.square") { openInSpotify() }
            if editable {
                Button("Editar nome", systemImage: "pencil") { newName = title ?? item.name; renaming = true }
                Button("Adicionar músicas", systemImage: "plus") { adding = true }
                Button("Trocar capa", systemImage: "photo") { picking = true }
                Button("Reorganizar ou remover", systemImage: "checklist") {
                    query = ""; sorting = "Original"; editMode = .active
                }
                Button("Tornar pública", systemImage: "globe") { setPublic(true) }
                Button("Tornar privada", systemImage: "lock") { setPublic(false) }
            }
            ShareLink(item: link) { Label("Compartilhar", systemImage: "square.and.arrow.up") }
            Button("Copiar link", systemImage: "link") { UIPasteboard.general.url = link }
            if editable {
                Button("Apagar playlist", systemImage: "trash", role: .destructive) { deleting = true }
            }
        } label: {
            Image(systemName: "ellipsis").frame(width: 32, height: 32).contentShape(.rect)
        }.accessibilityLabel("Mais opções")
    }

    private func openInSpotify() {
        if let url = URL(string: item.id) { openURL(url) }
    }

    private func shufflePlay() {
        Task { await spotify.play(context: item.id); await spotify.setting("/shuffle?state=true") }
    }

    private func setPublic(_ value: Bool) {
        Task {
            if await spotify.edit(item.id, "", method: "PUT", body: ["public": value]) {
                spotify.message = value ? "Playlist pública." : "Playlist privada."
            }
        }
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
    var translate = false
    @State private var nudge = 0.0
    @State private var translated: [Int: String] = [:]
    @State private var config: TranslationSession.Configuration?
    @State private var note: String?
    private var apple: Bool { style == "apple" }
    private var left: Bool { style != "nova" }
    @AppStorage("lyricSize") private var lyricSize = 22.0
    @AppStorage("lyricOffset") private var lyricOffset = 0.0
    @AppStorage("lyricStyle") private var style = "apple"

    var body: some View {
        VStack {
            TimelineView(.animation(paused: spotify.now?.is_playing != true)) { time in
                let playing = spotify.now?.is_playing == true
                let position = Double(spotify.now?.progress_ms ?? 0) / 1000
                    + (playing ? max(0, time.date.timeIntervalSince(spotify.fetched)) : 0) + lyricOffset + nudge
                let current = lines.lastIndex { $0.time <= position } ?? -1
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        VStack(alignment: left ? .leading : .center, spacing: apple ? 30 : left ? 22 : 24) {
                            if lines.isEmpty { Text("Sem letra sincronizada.").foregroundStyle(.secondary) }
                            ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                                VStack(alignment: left ? .leading : .center, spacing: 6) {
                                    row(index, line, current: current, at: position)
                                    if translate, let text = translated[line.id] {
                                        Text(text)
                                            .font(.system(size: lyricSize - 3, weight: .semibold))
                                            .multilineTextAlignment(left ? .leading : .center)
                                            .opacity(index == current ? 0.85 : 0.35)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: left ? .leading : .center)
                            }
                        }
                        .padding(.vertical, left ? 140 : 160)
                        .padding(.horizontal, 16)
                        .frame(maxWidth: .infinity, alignment: left ? .leading : .center)
                    }
                    .mask(LinearGradient(colors: [.clear, .black, .black, .clear], startPoint: .top, endPoint: .bottom))
                    .onChange(of: current) { _, index in
                        withAnimation(.spring(response: 0.8, dampingFraction: 0.85)) { proxy.scrollTo(max(0, index), anchor: apple ? UnitPoint(x: 0.5, y: 0.25) : .center) }
                    }
                }
            }
            if translate, let note { Text(note).font(.caption).foregroundStyle(.secondary) }
            if !lines.isEmpty {
                HStack(spacing: 16) {
                    Button("Atrasar", systemImage: "minus.circle") { nudge -= 0.3; keep() }.labelStyle(.iconOnly)
                    Text(syncLabel).font(.caption).monospacedDigit()
                    Button("Adiantar", systemImage: "plus.circle") { nudge += 0.3; keep() }.labelStyle(.iconOnly)
                }
            }
        }
        .task(id: spotify.now?.item?.uri) {
            lines = []; translated = [:]; note = nil; nudge = UserDefaults.standard.double(forKey: "nudge." + (spotify.now?.item?.uri ?? ""))
            if let track = spotify.now?.item { lines = await spotify.lyrics(for: track) }
        }
        .onChange(of: translate) { prepare() }
        .onChange(of: lines.map(\.text)) { prepare() }
        .translationTask(config) { session in
            let requests = lines.filter { !$0.text.isEmpty }
                .map { TranslationSession.Request(sourceText: $0.text, clientIdentifier: String($0.id)) }
            let song = spotify.now?.item?.uri
            do {
                let responses = try await session.translations(from: requests)
                guard spotify.now?.item?.uri == song else { return }
                var result: [Int: String] = [:]
                for response in responses {
                    if let id = response.clientIdentifier.flatMap({ Int($0) }), response.targetText != response.sourceText {
                        result[id] = response.targetText
                    }
                }
                translated = result
            } catch is CancellationError {
            } catch {
                note = "Não deu para traduzir esta letra."
            }
        }
    }

    /// Só traduz quando o botão está ligado. O idioma da música é detectado pelo próprio iPhone.
    private func prepare() {
        note = nil
        guard translate, !lines.isEmpty else { return }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(lines.map(\.text).joined(separator: "\n"))
        guard let language = recognizer.dominantLanguage else { note = "Não reconheci o idioma."; return }
        if language == .portuguese { note = "Essa letra já está em português."; return }
        let source = Locale.Language(identifier: language.rawValue)
        if config?.source == source { config?.invalidate() }
        else { config = TranslationSession.Configuration(source: source, target: Locale.Language(identifier: "pt-BR")) }
    }

    @ViewBuilder private func row(_ index: Int, _ line: Line, current: Int, at position: Double) -> some View {
        let active = index == current
        if left {
            let far = Double(min(abs(index - current), 4))
            Text(active ? letters(index, at: position) : AttributedString(line.text.isEmpty ? "•••" : line.text))
                .font(.system(size: lyricSize + (apple ? 10 : 4), weight: apple ? .bold : .heavy))
                .opacity(active ? 1 : (apple ? 0.5 : 0.45) - far * 0.06)
                .blur(radius: active ? 0 : far * (apple ? 1.2 : 0.7))
                .scaleEffect(active || apple ? 1 : 0.9, anchor: .leading)
                .shadow(color: .white.opacity(active && !apple ? 0.35 : 0), radius: 10)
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

    private var syncLabel: String {
        let kind: String = lines.contains { !$0.words.isEmpty } ? "Por palavra" : "Estimada"
        let value: String = String(format: "%+.1f", nudge)
        return "\(kind) • Sincronia \(value) s"
    }

    private func keep() {
        guard let uri = spotify.now?.item?.uri else { return }
        UserDefaults.standard.set(nudge, forKey: "nudge." + uri)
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
        let head = timed(index, at: position) ?? progress(index, at: position, length: Double(text.count) * 0.11 + 0.6) * Double(text.count)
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
        let head = timed(index, at: position).map { $0 + 1.5 } ?? max(0, (position - line.time) / length) * Double(text.count + 3)
        var result = AttributedString()
        for (i, character) in text.enumerated() {
            var piece = AttributedString(String(character))
            piece.foregroundColor = .white.opacity(0.3 + 0.7 * min(1, max(0, (head - Double(i)) / 3)))
            result += piece
        }
        return result
    }

    /// Quantas letras da linha já foram cantadas, pelos tempos de cada palavra.
    private func timed(_ index: Int, at position: Double) -> Double? {
        let words = lines[index].words
        if words.isEmpty { return nil }
        guard let n = words.lastIndex(where: { $0.start <= position }) else { return 0 }
        let word = words[n]
        let next = n + 1 < words.count ? words[n + 1].start : word.start + 0.6
        let end = max(word.start + 0.05, word.end ?? min(next, word.start + 1.5))
        return Double(word.offset) + Double(word.count) * min(1, (position - word.start) / (end - word.start))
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
            Button("Adicionar à fila", systemImage: "text.line.last.and.arrowtriangle.forward") {
                Task { await spotify.command("queue?uri=\(track.uri)") }
            }
            Menu("Adicionar à playlist", systemImage: "text.badge.plus") {
                ForEach(spotify.playlists.filter { spotify.owns($0.uri) }, id: \.uri) { list in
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
    @AppStorage("accent") private var accent = "Rosa"
    @Environment(\.dismiss) private var dismiss
    @State private var drag = CGSize.zero
    var body: some View {
        Cover(url: url, radius: 14)
            .rotation3DEffect(.degrees(drag.width / 8), axis: (x: 0, y: 1, z: 0))
            .rotation3DEffect(.degrees(-drag.height / 8), axis: (x: 1, y: 0, z: 0))
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                ZStack {
                    Color.black
                    AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
                        .blur(radius: 90).opacity(0.4)
                    RadialGradient(colors: [.clear, .black], center: .center, startRadius: 100, endRadius: 500)
                }.ignoresSafeArea()
            }
            .gesture(DragGesture().onChanged { drag = $0.translation }
                .onEnded { _ in withAnimation(.spring) { drag = .zero } })
            .overlay(alignment: .topLeading) {
                Button("Fechar", systemImage: "xmark") { dismiss() }.labelStyle(.iconOnly).font(.title2).padding(24)
                    .buttonStyle(.plain).foregroundStyle(accentColors[accent] ?? .pink)
            }
    }
}

struct ArtistView: View {
    @Environment(Spotify.self) private var spotify
    let item: Item
    @State private var songs: [Track] = []
    @State private var albums: [Album] = []
    @State private var appears: [Album] = []
    @State private var info: TopArtist?
    @State private var following = false
    @State private var loading = true
    @State private var allSongs = false
    @State private var filter = "Tudo"
    @State private var scrolled = false
    @State private var tone = Color(white: 0.15)

    private var photo: URL? { info?.images?.first?.url ?? item.url }
    private var liked: [Track] { spotify.liked.filter { $0.artists.contains { $0.uri == item.id } } }
    private var releases: [Album] {
        albums.filter {
            let ep = $0.album_type == "single" && ($0.total_tracks ?? 0) >= 4
            switch filter {
            case "Álbuns": return $0.album_type == "album"
            case "Singles": return $0.album_type == "single" && !ep
            case "EPs": return ep
            default: return true
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                actions
                if let m = spotify.message { Text(m).font(.footnote) }
                if loading { ProgressView().frame(maxWidth: .infinity) }
                if !songs.isEmpty { popular }
                if !liked.isEmpty { likedRow }
                if !albums.isEmpty { discography }
                if !appears.isEmpty { appearances }
            }.padding()
        }
        .background {
            ZStack {
                Color(white: 0.07)
                AsyncImage(url: photo) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
                    .blur(radius: 80).opacity(0.25)
                LinearGradient(colors: [tone.opacity(0.85), tone.opacity(0.25)], startPoint: .top, endPoint: .bottom)
            }.ignoresSafeArea()
        }
        .foregroundStyle(.white)
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 100 } action: { _, value in scrolled = value }
        .navigationTitle(scrolled ? item.name : "")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .task(id: photo) {
            guard let photo, let color = await averageColor(photo), !Task.isCancelled else { return }
            var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            color.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
            withAnimation { tone = Color(hue: h, saturation: min(1, s * 1.3), brightness: min(max(b, 0.3), 0.45)) }
        }
    }

    private func load() async {
        info = await spotify.artist(item.id)
        following = await spotify.isSaved(item.id)
        albums = await spotify.albums(of: item.id, groups: "album,single", pages: 5)
            .sorted { ($0.release_date ?? "") > ($1.release_date ?? "") }
        let query = "artist:\"\(item.name)\""
        var found = await spotify.search(query)
        if found.count == 10 { found += await spotify.search(query, offset: 10) }
        songs = found.filter { $0.artists.contains { $0.uri == item.id } }
        appears = await spotify.albums(of: item.id, groups: "appears_on", pages: 1)
        loading = false
    }

    private var header: some View {
        HStack(spacing: 16) {
            Cover(url: photo, radius: 56).frame(width: 112).shadow(radius: 16, y: 8)
            Text(item.name).font(.largeTitle.bold()).lineLimit(2).minimumScaleFactor(0.5)
            Spacer(minLength: 0)
        }
    }

    private var actions: some View {
        HStack(spacing: 18) {
            Button { Task { await spotify.play(context: item.id) } } label: {
                Image(systemName: "play.fill").font(.title2).foregroundStyle(.black)
                    .frame(width: 56, height: 56).background(.white, in: .circle)
            }.accessibilityLabel("Tocar")
            Button("Aleatório", systemImage: "shuffle") {
                Task { await spotify.play(context: item.id); await spotify.setting("/shuffle?state=true") }
            }.labelStyle(.iconOnly).font(.title2)
            followButton
            if let url = URL(string: "https://open.spotify.com/artist/" + (item.id.split(separator: ":").last.map(String.init) ?? "")) {
                Menu {
                    ShareLink("Compartilhar", item: url)
                    Link("Abrir no Spotify", destination: url)
                } label: { Image(systemName: "ellipsis").frame(width: 32, height: 32) }
            }
            Spacer(minLength: 0)
        }.buttonStyle(.plain)
    }

    private var followButton: some View {
        Button {
            let wanted = !following
            Task { if await spotify.setSaved(item.id, wanted) { following = wanted } }
        } label: {
            Label(following ? "Seguindo" : "Seguir", systemImage: following ? "checkmark" : "plus")
                .font(.footnote.bold())
                .padding(.horizontal, 16).padding(.vertical, 10)
                .glassEffect(.regular.interactive(), in: .capsule)
        }.buttonStyle(.plain)
    }

    private func detail(_ album: Album) -> Item {
        Item(id: album.uri, name: album.name, detail: item.name, url: album.images?.first?.url)
    }

    private var likedRow: some View {
        NavigationLink {
            LikedByArtist(artist: item.name, tracks: liked, photo: photo)
        } label: {
            HStack(spacing: 14) {
                Cover(url: photo, radius: 30).frame(width: 60)
                    .overlay(alignment: .bottomTrailing) { Image(systemName: "heart.fill").foregroundStyle(.green) }
                VStack(alignment: .leading) {
                    Text("Você curtiu").font(.headline)
                    Text("\(liked.count) músicas • \(Set(liked.compactMap { $0.album?.uri }).count) lançamentos")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }.contentShape(.rect)
        }.buttonStyle(.plain)
    }

    private var popular: some View {
        let likedURIs = Set(liked.map(\.uri))
        return VStack(alignment: .leading, spacing: 6) {
            Text("Populares").font(.title2.bold())
            ForEach(Array(songs.prefix(allSongs ? songs.count : 5).enumerated()), id: \.offset) { index, track in
                let current = spotify.now?.item?.uri == track.uri
                Button { Task { await spotify.play(tracks: songs[index...].map(\.uri)) } } label: {
                    HStack(spacing: 12) {
                        Group {
                            if current { Image(systemName: "waveform").symbolEffect(.variableColor.iterative, isActive: spotify.now?.is_playing == true) }
                            else { Text("\(index + 1)").font(.footnote).foregroundStyle(.white.opacity(0.6)) }
                        }.frame(width: 20)
                        Cover(url: track.album?.images?.first?.url, radius: 6).frame(width: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(track.name).font(.subheadline.bold()).lineLimit(1)
                            HStack(spacing: 4) {
                                if track.explicit == true { Image(systemName: "e.square.fill") }
                                Text(track.artists.map(\.name).joined(separator: ", ")).lineLimit(1)
                            }.font(.caption).foregroundStyle(.white.opacity(0.6))
                        }
                        Spacer(minLength: 0)
                        if likedURIs.contains(track.uri) { Image(systemName: "heart.fill").font(.caption) }
                        Text(String(format: "%d:%02d", track.duration_ms / 60000, track.duration_ms / 1000 % 60))
                            .font(.caption).monospacedDigit().foregroundStyle(.white.opacity(0.6))
                    }
                    .padding(8)
                    .background(.white.opacity(current ? 0.14 : 0), in: .rect(cornerRadius: 10))
                    .contentShape(.rect)
                }.buttonStyle(.plain).addToPlaylist(track)
            }
            if songs.count > 5 { pill(allSongs ? "Mostrar menos" : "Ver todas as \(songs.count) músicas") { allSongs.toggle() } }
        }
    }

    private var discography: some View {
        let list = releases
        return VStack(alignment: .leading, spacing: 14) {
            Text("Lançamentos").font(.title2.bold())
            HStack {
                ForEach(["Tudo", "Álbuns", "Singles", "EPs"], id: \.self) { name in
                    Button(name) { filter = name }
                        .font(.footnote.bold())
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(.white.opacity(filter == name ? 0.28 : 0.08), in: .capsule)
                }
            }.buttonStyle(.plain)
            if list.isEmpty { Text("Nada por aqui.").foregroundStyle(.secondary) }
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(list, id: \.uri) { album in
                        albumCard(album, subtitle: String((album.release_date ?? "").prefix(4)) + " · " + item.name)
                    }
                }
            }
        }
    }

    private func albumCard(_ album: Album, subtitle: String) -> some View {
        NavigationLink { Detail(item: detail(album)) } label: {
            VStack(alignment: .leading, spacing: 4) {
                Cover(url: album.images?.first?.url, radius: 12).shadow(radius: 8, y: 4)
                Text(album.name).font(.subheadline.bold()).lineLimit(1)
                Text(subtitle).font(.caption).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
            }.frame(width: 140)
        }.buttonStyle(.plain)
    }

    private var appearances: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Aparece em").font(.title2.bold())
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(appears, id: \.uri) { album in
                        albumCard(album, subtitle: album.artists?.first?.name ?? "")
                    }
                }
            }
        }
    }

    private func pill(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.footnote.bold())
            .padding(.horizontal, 20).padding(.vertical, 10)
            .overlay { Capsule().stroke(.white.opacity(0.4)) }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity)
    }
}

/// Calcula a posição a cada quadro, sem esperar a consulta de 3 em 3 segundos.
struct SeekBar: View {
    @Environment(Spotify.self) private var spotify
    var flat = false
    @State private var dragged: Double?

    var body: some View {
        let playing = spotify.now?.is_playing == true
        let total = Double(max(spotify.now?.item?.duration_ms ?? 1000, 1000)) / 1000
        TimelineView(.animation(paused: !playing)) { time in
            let elapsed = playing ? max(0, time.date.timeIntervalSince(spotify.fetched)) : 0
            let position = dragged ?? min(total, Double(spotify.now?.progress_ms ?? 0) / 1000 + elapsed)
            VStack(spacing: 2) {
                if flat {
                    GeometryReader { box in
                        Capsule().fill(.white.opacity(0.25))
                            .overlay(alignment: .leading) {
                                Rectangle().fill(.tint).frame(width: box.size.width * position / total)
                            }
                            .clipShape(.capsule)
                            .frame(height: dragged == nil ? 7 : 12)
                            .frame(maxHeight: .infinity)
                            .contentShape(.rect)
                            .gesture(DragGesture(minimumDistance: 0)
                                .onChanged { dragged = total * min(1, max(0, $0.location.x / box.size.width)) }
                                .onEnded { _ in
                                    guard let target = dragged else { return }
                                    Task { await spotify.seek(target); dragged = nil }
                                })
                    }.frame(height: 24)
                } else {
                    Slider(value: Binding(get: { position }, set: { dragged = $0 }), in: 0...total) { editing in
                        if editing {
                            dragged = position
                        } else if let target = dragged {
                            Task { await spotify.seek(target); dragged = nil }
                        }
                    }
                }
                HStack {
                    Text(clock(position))
                    Spacer()
                    Text("-" + clock(max(0, total - position)))
                }.font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
        }
    }

    private func clock(_ seconds: Double) -> String {
        String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60)
    }
}

struct Podcasts: View {
    @Environment(Spotify.self) private var spotify
    @State private var shows: [Show]?
    @State private var loading = true

    var body: some View {
        NavigationStack {
            List {
                if loading { ProgressView() }
                else if shows == nil { Text("Não deu para carregar os podcasts. Puxe para tentar de novo.") }
                else if shows?.isEmpty == true { Text("Você ainda não segue nenhum podcast.") }
                ForEach(shows ?? [], id: \.id) { show in
                    NavigationLink { Episodes(show: show) } label: {
                        HStack(spacing: 12) {
                            Cover(url: show.images?.first?.url, radius: 8).frame(width: 56)
                            VStack(alignment: .leading) {
                                Text(show.name).bold().lineLimit(2)
                                Text(show.publisher ?? "").font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                    }.listRowBackground(Color.clear)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background { Backdrop() }
            .navigationTitle("Podcasts")
            .task { await load() }
            .refreshable { await load() }
        }
    }

    private func load() async {
        shows = await spotify.shows()
        loading = false
    }
}

struct Episodes: View {
    @Environment(Spotify.self) private var spotify
    let show: Show
    @AppStorage("accent") private var accent = "Rosa"
    @State private var episodes: [Episode]?
    @State private var loading = true
    @State private var zoom = false

    private var tint: Color { accentColors[accent] ?? .pink }
    private var art: URL? { show.images?.first?.url }

    var body: some View {
        List {
            header
            if loading { ProgressView() }
            else if episodes == nil { Text("Não deu para carregar os episódios.") }
            ForEach(episodes ?? [], id: \.uri) { episode in
                Button { Task { await spotify.play(episode) } } label: { row(episode) }
                    .buttonStyle(PressStyle()).listRowBackground(Color.clear)
            }
        }
        .listStyle(.plain)
        .animation(.smooth, value: spotify.now?.item?.uri)
        .scrollContentBackground(.hidden)
        .background { Backdrop() }
        .navigationBarTitleDisplayMode(.inline)
        .task { episodes = await spotify.episodes(of: show.id); loading = false }
    }

    private var header: some View {
        VStack(spacing: 12) {
            Cover(url: art, radius: 14).frame(width: 220).shadow(radius: 20, y: 10)
                .onTapGesture { zoom = true }
                .fullScreenCover(isPresented: $zoom) { CoverViewer(url: art) }
            VStack(alignment: .leading, spacing: 2) {
                Text(show.name).font(.title2.bold())
                Text(show.publisher ?? "Podcast").font(.subheadline).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading)
            if let m = spotify.message { Text(m).font(.footnote) }
            HStack {
                ShareLink(item: URL(string: "https://open.spotify.com/show/" + show.id)!) {
                    Image(systemName: "square.and.arrow.up")
                }.accessibilityLabel("Compartilhar").tint(.secondary)
                Spacer()
                Button {
                    let list = episodes ?? []
                    if let next = list.first(where: { $0.resume_point?.fully_played != true }) ?? list.first {
                        Task { await spotify.play(next) }
                    }
                } label: {
                    Image(systemName: "play.fill").font(.title2).foregroundStyle(.black)
                        .frame(width: 56, height: 56).background(tint, in: .circle)
                }.accessibilityLabel("Tocar")
            }.buttonStyle(.borderless).font(.title3)
        }
        .frame(maxWidth: .infinity)
        .listRowBackground(Color.clear).listRowSeparator(.hidden)
    }

    private func row(_ episode: Episode) -> some View {
        HStack(spacing: 12) {
            Cover(url: episode.images?.first?.url, radius: 8).frame(width: 56)
            VStack(alignment: .leading, spacing: 4) {
                Text(episode.name).lineLimit(2)
                    .foregroundStyle(spotify.now?.item?.uri == episode.uri ? tint : Color.primary)
                Text(detail(episode)).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }

    private func detail(_ e: Episode) -> String {
        var parts = [e.release_date ?? "", "\(e.duration_ms / 60000) min"]
        if e.resume_point?.fully_played == true { parts.append("Ouvido") }
        else if let ms = e.resume_point?.resume_position_ms, ms > 0 { parts.append("Parou em \(ms / 60000) min") }
        return parts.joined(separator: " • ")
    }
}

struct LikedByArtist: View {
    @Environment(Spotify.self) private var spotify
    @AppStorage("accent") private var accent = "Rosa"
    let artist: String
    let tracks: [Track]
    let photo: URL?
    private var tint: Color { accentColors[accent] ?? .pink }

    var body: some View {
        List {
            VStack(spacing: 12) {
                Cover(url: photo, radius: 90).frame(width: 180).shadow(radius: 20, y: 10)
                Text(artist).font(.title.bold()).multilineTextAlignment(.center)
                Text(tracks.count == 1 ? "1 música curtida" : "\(tracks.count) músicas curtidas")
                    .font(.subheadline).foregroundStyle(.secondary)
                HStack(spacing: 12) {
                    Button { play(tracks.map(\.uri)) } label: { Label("Tocar", systemImage: "play.fill").foregroundStyle(.black).frame(maxWidth: .infinity) }
                        .buttonStyle(.glassProminent)
                    Button { play(tracks.map(\.uri).shuffled()) } label: { Label("Aleatório", systemImage: "shuffle").foregroundStyle(tint).frame(maxWidth: .infinity) }
                        .buttonStyle(.glass)
                }.controlSize(.large).tint(tint)
                if let m = spotify.message { Text(m).font(.footnote) }
            }
            .frame(maxWidth: .infinity)
            .listRowBackground(Color.clear).listRowSeparator(.hidden)

            ForEach(Array(tracks.enumerated()), id: \.offset) { index, track in
                Button { spotify.preview(track); play(tracks[index...].map(\.uri)) } label: {
                    HStack(spacing: 12) {
                        Cover(url: track.album?.images?.first?.url, radius: 8).frame(width: 52)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(track.name).bold().lineLimit(1)
                                .foregroundStyle(spotify.now?.item?.uri == track.uri ? tint : Color.primary)
                            Text(track.artists.map(\.name).joined(separator: ", "))
                                .font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        Text(String(format: "%d:%02d", track.duration_ms / 60000, track.duration_ms / 1000 % 60))
                            .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                    }.contentShape(.rect)
                }
                .buttonStyle(PressStyle()).listRowBackground(Color.clear).listRowSeparator(.hidden)
                .addToPlaylist(track)
                .swipeToQueue(track)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background { Backdrop() }
        .navigationTitle("Você curtiu")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func play(_ uris: [String]) {
        Task { await spotify.play(tracks: Array(uris.prefix(100))) }
    }
}

/// A linha afunda e acende enquanto o dedo está nela.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(.rect)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .background(.white.opacity(configuration.isPressed ? 0.12 : 0), in: .rect(cornerRadius: 10))
            .animation(.spring(response: 0.3, dampingFraction: 0.65), value: configuration.isPressed)
    }
}

/// O botão encolhe ao toque e volta com efeito de mola.
struct Bounce: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(.rect)
            .scaleEffect(configuration.isPressed ? 0.78 : 1)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.5), value: configuration.isPressed)
    }
}

struct HomePodcasts: View {
    @Environment(Spotify.self) private var spotify
    @State private var shows: [Show]?
    @State private var loading = true

    var body: some View {
        VStack {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
            ForEach(shows ?? [], id: \.id) { show in
                NavigationLink { Episodes(show: show) } label: {
                    VStack(alignment: .leading) {
                        Cover(url: show.images?.first?.url, radius: 12)
                        Text(show.name).font(.footnote.bold()).lineLimit(1)
                    }
                }.buttonStyle(.plain)
            }
        }
        .padding(.horizontal)
        if loading { ProgressView().frame(maxWidth: .infinity) }
        else if shows?.isEmpty != false { Text("Nenhum podcast para mostrar.").padding(.horizontal) }
        }
        .task { shows = await spotify.shows(); loading = false }
    }
}

/// Os cartões encolhem de leve enquanto o dedo está neles.
struct Press: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(response: 0.35, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

struct NewPlaylist: View {
    @Environment(Spotify.self) private var spotify
    @Environment(\.dismiss) private var dismiss
    @AppStorage("accent") private var accent = "Rosa"
    let suggestion: String
    @State private var name = ""
    @State private var selection: TextSelection?
    @FocusState private var typing: Bool

    var body: some View {
        VStack(spacing: 36) {
            Text("Dê um nome à sua playlist").font(.title3.bold())
            VStack(spacing: 8) {
                TextField("Nome", text: $name, selection: $selection)
                    .font(.largeTitle.bold()).multilineTextAlignment(.center)
                    .focused($typing).submitLabel(.done).onSubmit(create)
                Rectangle().fill(.white.opacity(0.4)).frame(height: 1)
            }
            Button(action: create) {
                Text("Criar").font(.headline).foregroundStyle(.black)
                    .padding(.horizontal, 40).padding(.vertical, 16)
                    .background(accentColors[accent] ?? .pink, in: .capsule)
            }.buttonStyle(Bounce())
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .topTrailing) {
            Button("Fechar", systemImage: "xmark") { dismiss() }
                .labelStyle(.iconOnly).font(.title3).foregroundStyle(.white)
                .frame(width: 44, height: 44).glassEffect(.regular.interactive(), in: .circle)
                .padding()
        }
        .background {
            LinearGradient(colors: [Color(white: 0.35), Color(white: 0.1)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        }
        .task {
            name = suggestion
            typing = true
            try? await Task.sleep(for: .milliseconds(400))
            selection = TextSelection(range: name.startIndex..<name.endIndex)
        }
    }

    private func create() {
        let final = name.trimmingCharacters(in: .whitespaces)
        if final.isEmpty { return }
        dismiss()
        Task { await spotify.createPlaylist(final) }
    }
}

struct MixedBadge: View {
    @AppStorage("accent") private var accent = "Rosa"
    var body: some View {
        Label("Mixada", systemImage: "slider.vertical.3")
            .font(.caption.bold()).foregroundStyle(accentColors[accent] ?? .pink)
    }
}

struct LyricCard: View {
    @Environment(Spotify.self) private var spotify
    @Environment(\.dismiss) private var dismiss
    let track: Track
    @State private var lines: [Line] = []
    @State private var chosen: Set<Int> = []
    @State private var tone = Color(white: 0.3)
    @State private var cover: UIImage?
    @State private var loading = true
    @State private var next = false

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Button("Fechar", systemImage: "chevron.down") { dismiss() }.labelStyle(.iconOnly).font(.title2)
                Spacer()
                VStack {
                    Text("Selecionar letra").font(.subheadline.bold())
                    Text("\(chosen.count) de 4 linhas").font(.footnote.bold())
                }
                Spacer()
                Color.clear.frame(width: 28, height: 1)
            }.padding()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    if loading { ProgressView() }
                    else if lines.isEmpty { Text("Sem letra para esta música.") }
                    ForEach(lines.filter { !$0.text.isEmpty }) { line in
                        let on = chosen.contains(line.id)
                        Button {
                            if on { chosen.remove(line.id) } else if chosen.count < 4 { chosen.insert(line.id) }
                        } label: {
                            Text(line.text).font(.title2.bold()).multilineTextAlignment(.leading)
                                .foregroundStyle(on ? tone : .black.opacity(0.45))
                                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                                .background(on ? Color.black : .clear, in: .rect(cornerRadius: 16))
                        }.buttonStyle(PressStyle())
                    }
                }.padding(.horizontal)
            }
            Button { next = true } label: {
                Text("Continuar").font(.headline).foregroundStyle(.black)
                    .padding(.horizontal, 36).padding(.vertical, 16).background(.white, in: .capsule)
            }
            .buttonStyle(Bounce()).disabled(chosen.isEmpty).opacity(chosen.isEmpty ? 0.5 : 1)
        }
        .foregroundStyle(.black)
        .background { tone.ignoresSafeArea() }
        .animation(.snappy, value: chosen)
        .sheet(isPresented: $next) {
            SharePreviewSheet(track: track, verses: lines.filter { chosen.contains($0.id) }.map(\.text).joined(separator: "\n"), cover: cover, tone: tone)
        }
        .task {
            lines = await spotify.lyrics(for: track)
            loading = false
            guard let url = track.album?.images?.first?.url else { return }
            if let color = await averageColor(url) {
                var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
                color.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
                tone = Color(hue: h, saturation: min(s, 0.6), brightness: max(b, 0.6))
            }
            if let (data, _) = try? await URLSession.shared.data(from: url) { cover = UIImage(data: data) }
        }
    }
}

/// Carrega a capa e a cor e abre o cartão da música.
struct SongCard: View {
    let track: Track
    @State private var cover: UIImage?
    @State private var tone = Color(white: 0.3)
    @State private var ready = false

    var body: some View {
        Group {
            if ready { SharePreviewSheet(track: track, verses: "", cover: cover, tone: tone, song: true) }
            else { ProgressView() }
        }
        .task {
            if let url = track.album?.images?.first?.url {
                if let color = await averageColor(url) {
                    var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
                    color.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
                    tone = Color(hue: h, saturation: min(s, 0.7), brightness: min(max(b, 0.35), 0.7))
                }
                if let (data, _) = try? await URLSession.shared.data(from: url) { cover = UIImage(data: data) }
            }
            ready = true
        }
    }
}

struct SharePreviewSheet: View {
    let track: Track
    let verses: String
    let cover: UIImage?
    let tone: Color
    var song = false
    @State private var kind = "Letra"
    @State private var style = 0

    private var names: String { track.artists.map(\.name).joined(separator: ", ") }
    private var ink: Color { kind == "Letra" && style == 0 ? .black : .white }
    private var fill: AnyShapeStyle {
        style == 0 ? AnyShapeStyle(tone) : style == 1 ? AnyShapeStyle(LinearGradient(colors: [tone, .black], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color(white: 0.04))
    }

    @ViewBuilder private var art: some View {
        if let cover { Image(uiImage: cover).resizable().scaledToFit().clipShape(.rect(cornerRadius: 8)) }
    }

    private var card: some View {
        Group {
            if kind == "Letra" {
                VStack(alignment: .leading, spacing: 22) {
                    HStack(spacing: 12) {
                        art.frame(width: 52, height: 52)
                        VStack(alignment: .leading) {
                            Text(track.name).bold().lineLimit(1)
                            Text(names).font(.subheadline).lineLimit(1)
                        }
                    }
                    Text(verses).font(.title2.bold())
                    Text("Spot").font(.headline)
                }.padding(24)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    art
                    Text(track.name).font(.title3.bold()).lineLimit(2)
                    Text(names).opacity(0.7).lineLimit(1)
                    Text("Spot").font(.headline)
                }
                .padding(20).background(.black.opacity(0.65), in: .rect(cornerRadius: 12)).padding(30)
            }
        }
        .foregroundStyle(ink)
        .frame(width: 320)
        .background(fill, in: .rect(cornerRadius: 24))
    }

    @MainActor private var rendered: Image {
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        return Image(uiImage: renderer.uiImage ?? UIImage())
    }

    var body: some View {
        let image = rendered
        VStack(spacing: 18) {
            ScrollView { card.padding(.top, 24) }
                .onAppear { if song { kind = "Música" } }
            if !song { Picker("Tipo", selection: $kind) {
                Text("Música").tag("Música")
                Text("Letra").tag("Letra")
            }.pickerStyle(.segmented).frame(width: 200) }
            HStack(spacing: 24) {
                ForEach(0..<3, id: \.self) { index in
                    Button { style = index } label: {
                        Circle().fill(index == 0 ? AnyShapeStyle(tone) : index == 1 ? AnyShapeStyle(LinearGradient(colors: [tone, .black], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color.black))
                            .frame(width: 44, height: 44)
                            .overlay { Circle().stroke(.white.opacity(style == index ? 1 : 0.25), lineWidth: 3) }
                    }.accessibilityLabel("Cor \(index + 1)")
                }
            }
            HStack(spacing: 40) {
                Button {
                    UIPasteboard.general.string = "https://open.spotify.com/" + track.uri.split(separator: ":").dropFirst().joined(separator: "/")
                } label: { Label("Copiar link", systemImage: "link") }
                ShareLink(item: image, preview: SharePreview(track.name, image: image)) {
                    Label("Compartilhar", systemImage: "square.and.arrow.up")
                }
            }.font(.headline).foregroundStyle(.white)
        }
        .padding(.bottom)
        .animation(.snappy, value: style)
        .presentationDragIndicator(.visible)
    }
}

struct Stats: View {
    @Environment(Spotify.self) private var spotify
    @State private var range = "short_term"
    @State private var tracks: [Track] = []
    @State private var artists: [TopArtist] = []
    @State private var loading = true
    @State private var recap = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Picker("Período", selection: $range) {
                    Text("4 semanas").tag("short_term")
                    Text("6 meses").tag("medium_term")
                    Text("1 ano").tag("long_term")
                }.pickerStyle(.segmented)
                if loading { ProgressView().frame(maxWidth: .infinity) }
                else if tracks.isEmpty && artists.isEmpty { Text("Sem dados para este período.") }
                HStack(alignment: .top, spacing: 12) {
                    if let top = artists.first { big("Artista mais ouvido", top.name, top.images?.first?.url, radius: 100) }
                    if let top = tracks.first { big("Música mais ouvida", top.name, top.album?.images?.first?.url, radius: 8) }
                }
                if !loading && !(artists.isEmpty && tracks.isEmpty) {
                    Button("Criar retrospectiva", systemImage: "sparkles") { recap = true }
                        .buttonStyle(.glassProminent).controlSize(.large).frame(maxWidth: .infinity)
                }
                if !artists.isEmpty {
                    list("Artistas mais ouvidos", artists.map { ($0.name, "Artista", $0.images?.first?.url) }, radius: 24)
                }
                if !tracks.isEmpty {
                    list("Músicas mais ouvidas", tracks.map { ($0.name, $0.artists.first?.name ?? "", $0.album?.images?.first?.url) }, radius: 6)
                }
            }.padding()
        }
        .background { Color(white: 0.07).ignoresSafeArea() }
        .navigationTitle("Estatísticas musicais")
        .sheet(isPresented: $recap) {
            RecapSheet(period: range == "short_term" ? "Últimas 4 semanas" : range == "medium_term" ? "Últimos 6 meses" : "Último ano",
                       artists: artists.prefix(5).map(\.name), songs: tracks.prefix(5).map(\.name),
                       photo: artists.first?.images?.first?.url)
        }
        .task(id: range) { await load() }
    }

    private func load() async {
        loading = true
        let songs: Page<Track>? = try? await spotify.get("me/top/tracks?limit=10&time_range=\(range)")
        let people: Page<TopArtist>? = try? await spotify.get("me/top/artists?limit=10&time_range=\(range)")
        if Task.isCancelled { return }
        tracks = songs?.items ?? []
        artists = people?.items ?? []
        loading = false
    }

    private func big(_ title: String, _ name: String, _ url: URL?, radius: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.footnote.bold()).foregroundStyle(.secondary)
            Text(name).font(.title3.bold()).lineLimit(2, reservesSpace: true)
            Cover(url: url, radius: radius)
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.07), in: .rect(cornerRadius: 12))
    }

    private func list(_ title: String, _ rows: [(String, String, URL?)], radius: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                HStack(spacing: 12) {
                    Text("\(index + 1)").bold().frame(width: 24)
                    Cover(url: row.2, radius: radius).frame(width: 48)
                    VStack(alignment: .leading) {
                        Text(row.0).bold().lineLimit(1)
                        Text(row.1).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(14).background(.white.opacity(0.07), in: .rect(cornerRadius: 12))
    }
}

/// Player deitado: a tela é girada por dentro, então não depende da rotação do iPhone.
struct LandscapePlayer: View {
    @Environment(Spotify.self) private var spotify
    @Environment(\.dismiss) private var dismiss
    @AppStorage("awake") private var awake = false
    @State private var showLyrics = true
    @State private var appeared = false
    @AppStorage("coverColors") private var coverColors = false
    @AppStorage("coverHue") private var hue = 0.0
    @AppStorage("coverSat") private var sat = 0.0
    @Namespace private var space

    var body: some View {
        GeometryReader { screen in
            let width = screen.size.width, height = screen.size.height
            HStack(spacing: 32) {
                if showLyrics {
                    VStack(spacing: 8) {
                        art.frame(maxHeight: height * 0.42).matchedGeometryEffect(id: "art", in: space)
                        controls.matchedGeometryEffect(id: "controls", in: space, properties: .position)
                    }.frame(width: width * 0.36)
                    LyricsView()
                        .id(spotify.now?.item?.uri)
                        .transition(.asymmetric(insertion: .move(edge: .bottom), removal: .move(edge: .top)).combined(with: .opacity))
                } else {
                    art.frame(maxWidth: width * 0.45).matchedGeometryEffect(id: "art", in: space)
                    controls.matchedGeometryEffect(id: "controls", in: space, properties: .position)
                        .transition(.opacity)
                }
            }
            .animation(.spring(response: 0.6, dampingFraction: 0.85), value: spotify.now?.item?.uri)
            .padding(.leading, 64).padding(.trailing, 24).padding(.vertical, 12)
            .scaleEffect(appeared ? 1 : 0.92)
            .opacity(appeared ? 1 : 0)
            .overlay(alignment: .topLeading) {
                Button("Fechar", systemImage: "chevron.down") { dismiss() }
                    .labelStyle(.iconOnly).font(.title3).padding(16)
            }
            .frame(width: width, height: height)
        }
        .foregroundStyle(.white)
        .buttonStyle(Bounce())
        .background {
            ZStack {
                Color.black
                AsyncImage(url: spotify.now?.item?.album?.images?.first?.url) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
                    .blur(radius: 80).opacity(0.45)
                    .id(spotify.now?.item?.uri).transition(.opacity)
                if coverColors { LinearGradient(colors: [coverColor(hue, sat, 0.55).opacity(0.6), .clear], startPoint: .top, endPoint: .bottom) }
            }.ignoresSafeArea()
            .animation(.smooth(duration: 0.8), value: spotify.now?.item?.uri)
        }
        .tint(coverColors ? coverColor(hue, sat, 1) : .white)
        .statusBarHidden()
        .animation(.spring(response: 0.6, dampingFraction: 0.82), value: showLyrics)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            Orientation.turn(.landscapeRight)
            withAnimation(.spring(response: 0.7, dampingFraction: 0.8)) { appeared = true }
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = awake; Orientation.turn(.portrait) }
    }

    private var art: some View {
        PlayerArt(url: spotify.now?.item?.album?.images?.first?.url, radius: 14)
            .aspectRatio(1, contentMode: .fit)
            .id(spotify.now?.item?.uri)
            .transition(.push(from: .trailing))
            .scaleEffect(spotify.now?.is_playing == true ? 1 : 0.9)
            .shadow(radius: 20, y: 10)
            .animation(.spring(response: 0.55, dampingFraction: 0.7), value: spotify.now?.is_playing)
            .animation(.spring(response: 0.55, dampingFraction: 0.8), value: spotify.now?.item?.uri)
    }

    private var controls: some View {
        let track = spotify.now?.item
        let playing = spotify.now?.is_playing == true
        return VStack(spacing: 8) {
            VStack(alignment: .leading) {
                Text(track?.name ?? "Nada tocando").font(.headline).lineLimit(1)
                Text(track?.artists.map(\.name).joined(separator: ", ") ?? "").font(.subheadline).opacity(0.6).lineLimit(1)
            }.frame(maxWidth: .infinity, alignment: .leading)
            .id(track?.uri)
            .transition(.push(from: .trailing))
            SeekBar(flat: true)
            HStack {
                Button("Aleatório", systemImage: "shuffle") { Task { await spotify.toggleShuffle() } }
                    .opacity(spotify.now?.shuffle_state == true ? 1 : 0.45)
                Spacer()
                Button("Anterior", systemImage: "backward.fill") { Task { await spotify.previous() } }
                Spacer()
                Button(playing ? "Pausar" : "Tocar", systemImage: playing ? "pause.circle.fill" : "play.circle.fill") {
                    Task { await spotify.togglePlay() }
                }.font(.system(size: 44)).contentTransition(.symbolEffect(.replace))
                Spacer()
                Button("Próxima", systemImage: "forward.fill") { Task { await spotify.command("next") } }
                Spacer()
                Button("Letra", systemImage: "music.mic") { showLyrics.toggle() }
                    .opacity(showLyrics ? 1 : 0.45)
            }.labelStyle(.iconOnly).font(.title3)
        }
    }
}

/// Cor tirada da capa. O brilho é escolhido por quem usa, para o texto continuar legível.
func coverColor(_ hue: Double, _ saturation: Double, _ brightness: Double) -> Color {
    Color(hue: hue, saturation: min(saturation, brightness == 1 ? 0.45 : 0.7), brightness: brightness)
}

struct ModesSection: View {
    @State private var clock = false
    @State private var car = false
    @AppStorage("holo") private var holo = true
    @AppStorage("bpmHaptics") private var bpmHaptics = false
    var body: some View {
        Section("Modos") {
            Toggle("Capa holográfica", isOn: $holo)
            Toggle("Batida no BPM", isOn: $bpmHaptics)
            Button("Modo relógio", systemImage: "clock") { clock = true }
                .fullScreenCover(isPresented: $clock) { Sideways { ClockMode() } }
            Button("Modo carro", systemImage: "car") { car = true }
                .fullScreenCover(isPresented: $car) { Sideways { CarMode() } }
        }
    }
}

/// Tela deitada, sempre acesa, com um botão para sair.
struct Sideways<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("awake") private var awake = false
    @ViewBuilder let content: Content
    var body: some View {
        GeometryReader { screen in
            content
                .padding(.horizontal, 64).padding(.vertical, 20)
                .frame(width: screen.size.width, height: screen.size.height)
                .overlay(alignment: .topLeading) {
                    Button("Fechar", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly).font(.title2).padding(20)
                }
        }
        .background { Color.black.ignoresSafeArea() }
        .foregroundStyle(.white)
        .buttonStyle(Bounce())
        .statusBarHidden()
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true; Orientation.turn(.landscapeRight) }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = awake; Orientation.turn(.portrait) }
    }
}

struct ClockMode: View {
    @Environment(Spotify.self) private var spotify
    @AppStorage("lyricOffset") private var offset = 0.0
    @State private var lines: [Line] = []
    @AppStorage("redClock") private var red = true

    var body: some View {
        let track = spotify.now?.item
        TimelineView(.periodic(from: .now, by: 0.25)) { time in
            let elapsed = spotify.now?.is_playing == true ? max(0, time.date.timeIntervalSince(spotify.fetched)) : 0
            let position = Double(spotify.now?.progress_ms ?? 0) / 1000 + elapsed + offset
            let line = lines.last { $0.time <= position }?.text ?? ""
            HStack(spacing: 40) {
                AnalogClock(color: red ? Color(red: 0.93, green: 0.2, blue: 0.14) : .white)
                    .frame(maxWidth: .infinity)
                    .onTapGesture { red.toggle() }
                VStack(spacing: 8) {
                    Cover(url: track?.album?.images?.first?.url, radius: 24).aspectRatio(1, contentMode: .fit)
                        .id(track?.uri).transition(.push(from: .trailing))
                    Text(track?.name ?? "Nada tocando").font(.headline).lineLimit(1)
                    Text(track?.artists.map(\.name).joined(separator: ", ") ?? "").font(.subheadline).opacity(0.6).lineLimit(1)
                    Text(line).font(.body.bold()).multilineTextAlignment(.center).lineLimit(2).frame(height: 48, alignment: .top)
                        .id(line).transition(.push(from: .bottom))
                }
                .frame(maxWidth: .infinity)
            }
            .animation(.smooth, value: line)
            .animation(.spring(response: 0.6, dampingFraction: 0.85), value: track?.uri)
        }
        .task(id: track?.uri) {
            lines = []
            if let track { lines = await spotify.lyrics(for: track) }
        }
    }
}

struct CarMode: View {
    @Environment(Spotify.self) private var spotify

    var body: some View {
        let track = spotify.now?.item
        let playing = spotify.now?.is_playing == true
        VStack(spacing: 24) {
            VStack(spacing: 4) {
                Text(track?.name ?? "Nada tocando").font(.system(size: 34, weight: .heavy)).lineLimit(1)
                Text(track?.artists.map(\.name).joined(separator: ", ") ?? "").font(.title2).opacity(0.6).lineLimit(1)
            }
            .id(track?.uri).transition(.push(from: .trailing))
            HStack(spacing: 16) {
                big("backward.fill", "Anterior") { await spotify.previous() }
                big(playing ? "pause.fill" : "play.fill", playing ? "Pausar" : "Tocar") { await spotify.togglePlay() }
                big("forward.fill", "Próxima") { await spotify.command("next") }
            }
        }
        .animation(.spring(response: 0.6, dampingFraction: 0.85), value: track?.uri)
    }

    private func big(_ icon: String, _ label: String, action: @escaping () async -> Void) -> some View {
        Button { Task { await action() } } label: {
            Image(systemName: icon).font(.system(size: 64))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.white.opacity(0.14), in: .rect(cornerRadius: 28))
        }
        .accessibilityLabel(label)
        .sensoryFeedback(.impact, trigger: spotify.now?.is_playing)
    }
}

/// Mostrador de ponteiros no estilo do iPhone, com o ponteiro de segundos deslizando.
struct AnalogClock: View {
    /// Cor dos números e ponteiros. Branco usa o segundo laranja; outra cor pinta tudo (modo noturno).
    let color: Color

    private var accent: Color { color == .white ? .orange : color }

    var body: some View {
        ZStack {
            // O mostrador é parado: fica fora da animação para não ser redesenhado a cada quadro.
            Canvas { context, size in face(context, size) }
            TimelineView(.animation) { time in
                Canvas { context, size in hands(context, size, time.date) }
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func point(_ size: CGSize, _ turn: Double, _ distance: Double) -> CGPoint {
        let radius = Double(min(size.width, size.height)) / 2
        let angle = turn * 2 * Double.pi - Double.pi / 2
        return CGPoint(x: Double(size.width) / 2 + cos(angle) * radius * distance,
                       y: Double(size.height) / 2 + sin(angle) * radius * distance)
    }

    private func line(_ context: GraphicsContext, _ size: CGSize, _ turn: Double,
                      _ from: Double, _ to: Double, _ width: Double, _ shade: Color) {
        var path = Path()
        path.move(to: point(size, turn, from))
        path.addLine(to: point(size, turn, to))
        let radius = Double(min(size.width, size.height)) / 2
        context.stroke(path, with: .color(shade), style: StrokeStyle(lineWidth: radius * width, lineCap: .round))
    }

    private func dot(_ context: GraphicsContext, _ size: CGSize, _ scale: Double, _ shade: Color) {
        let side = Double(min(size.width, size.height)) / 2 * scale
        let box = CGRect(x: Double(size.width) / 2 - side, y: Double(size.height) / 2 - side,
                         width: side * 2, height: side * 2)
        context.fill(Path(ellipseIn: box), with: .color(shade))
    }

    private func face(_ context: GraphicsContext, _ size: CGSize) {
        let radius = Double(min(size.width, size.height)) / 2
        for i in 0..<60 {
            let major = i % 5 == 0
            line(context, size, Double(i) / 60, 0.93, 0.985, major ? 0.022 : 0.012, major ? color : color.opacity(0.4))
        }
        for hour in 1...12 {
            context.draw(Text("\(hour)").font(.system(size: radius * 0.22, weight: .medium)).foregroundStyle(color),
                         at: point(size, Double(hour) / 12, 0.74))
        }
    }

    private func hands(_ context: GraphicsContext, _ size: CGSize, _ date: Date) {
        let time = Calendar.current.dateComponents([.hour, .minute, .second, .nanosecond], from: date)
        // A fração do segundo é o que faz o ponteiro deslizar em vez de pular.
        let second = Double(time.second ?? 0) + Double(time.nanosecond ?? 0) / 1_000_000_000
        let minute = Double(time.minute ?? 0) + second / 60
        let hour = Double((time.hour ?? 0) % 12) + minute / 60

        // Hora e minuto: haste fina perto do centro e corpo grosso arredondado.
        for (turn, length) in [(hour / 12, 0.52), (minute / 60, 0.89)] {
            line(context, size, turn, 0, 0.17, 0.028, color)
            line(context, size, turn, 0.19, length, 0.08, color)
        }
        dot(context, size, 0.045, color)

        line(context, size, second / 60, -0.17, 0.98, 0.012, accent)
        dot(context, size, 0.03, accent)
        dot(context, size, 0.014, .black)
    }
}

/// Capa do player: quadrada, ou girando num toca-discos se o vinil estiver ligado.
struct PlayerArt: View {
    let url: URL?
    let radius: CGFloat
    @AppStorage("vinyl") private var vinyl = false

    var body: some View {
        if vinyl { Vinyl(url: url) } else { Cover(url: url, radius: radius).modifier(Holo()) }
    }
}

struct Vinyl: View {
    @Environment(Spotify.self) private var spotify
    let url: URL?
    @State private var turned = 0.0
    @State private var since: Date?

    var body: some View {
        let playing = spotify.now?.is_playing == true
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                GeometryReader { box in
                    let side = min(box.size.width, box.size.height)
                    ZStack {
                        TimelineView(.animation(paused: !playing)) { time in
                            // 200 graus por segundo = 33 rotações por minuto.
                            disc(side * 0.9)
                                .rotationEffect(.degrees(turned + (since.map { time.date.timeIntervalSince($0) } ?? 0) * 200))
                        }
                        .position(x: side * 0.45, y: side * 0.55)
                        arm(side)
                            .rotationEffect(.degrees(playing ? 16 : -6), anchor: .top)
                            .position(x: side * 0.92, y: side * 0.375)
                            .animation(.spring(response: 0.8, dampingFraction: 0.8), value: playing)
                    }
                    .frame(width: side, height: side)
                }
            }
            .onChange(of: playing, initial: true) { _, on in
                if on { since = .now }
                else if let start = since {
                    turned = (turned + Date.now.timeIntervalSince(start) * 200).truncatingRemainder(dividingBy: 360)
                    since = nil
                }
            }
    }

    private func disc(_ size: CGFloat) -> some View {
        ZStack {
            Circle().fill(Color(white: 0.05))
            ForEach(0..<6, id: \.self) { ring in
                Circle().stroke(.white.opacity(0.08), lineWidth: 1).padding(size * (0.02 + 0.03 * CGFloat(ring)))
            }
            Cover(url: url, radius: size).frame(width: size * 0.56)
            Circle().fill(.black).frame(width: size * 0.04)
        }
        .frame(width: size, height: size)
    }

    /// Braço do toca-discos, preso pelo topo.
    private func arm(_ side: CGFloat) -> some View {
        VStack(spacing: 0) {
            Capsule().fill(Color(white: 0.75)).frame(width: side * 0.022, height: side * 0.48)
            RoundedRectangle(cornerRadius: 3).fill(Color(white: 0.9)).frame(width: side * 0.06, height: side * 0.07)
        }
        .overlay(alignment: .top) {
            Circle().fill(Color(white: 0.55)).frame(width: side * 0.09, height: side * 0.09).offset(y: -side * 0.045)
        }
        .shadow(radius: 4, y: 3)
    }
}

/// Cartão de retrospectiva para compartilhar.
struct RecapSheet: View {
    let period: String
    let artists: [String]
    let songs: [String]
    let photo: URL?
    @State private var picture: UIImage?
    @State private var rendered: Image?

    private var card: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Minha retrospectiva").font(.title.bold())
            Text(period).font(.subheadline).opacity(0.75)
            if let picture {
                Image(uiImage: picture).resizable().scaledToFill()
                    .frame(width: 180, height: 180).clipShape(.circle).frame(maxWidth: .infinity)
            }
            ranking("Top artistas", artists)
            ranking("Top músicas", songs)
            Text("Spot").font(.headline)
        }
        .padding(24)
        .foregroundStyle(.white)
        .frame(width: 320, alignment: .leading)
        .background(LinearGradient(colors: [.pink, .purple, .black], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: .rect(cornerRadius: 24))
    }

    private func ranking(_ title: String, _ names: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline).opacity(0.75)
            ForEach(Array(names.enumerated()), id: \.offset) { index, name in
                Text("\(index + 1). \(name)").bold().lineLimit(1)
            }
        }
    }

    var body: some View {
        VStack(spacing: 18) {
            ScrollView { card.padding(.top, 24) }
            if let rendered {
                ShareLink(item: rendered, preview: SharePreview("Minha retrospectiva", image: rendered)) {
                    Label("Compartilhar", systemImage: "square.and.arrow.up")
                }.buttonStyle(.glassProminent).controlSize(.large)
            } else { ProgressView() }
        }
        .padding(.bottom)
        .presentationDragIndicator(.visible)
        .task {
            if let photo, let (data, _) = try? await URLSession.shared.data(from: photo) { picture = UIImage(data: data) }
            let renderer = ImageRenderer(content: card)
            renderer.scale = 3
            if let image = renderer.uiImage { rendered = Image(uiImage: image) }
        }
    }
}

/// Deslizar a música para a direita coloca na fila.
struct SwipeToQueue: ViewModifier {
    @Environment(Spotify.self) private var spotify
    let track: Track
    @State private var added = 0

    func body(content: Content) -> some View {
        content
            .swipeActions(edge: .leading) {
                Button("Fila", systemImage: "text.badge.plus") {
                    added += 1
                    Task { await spotify.command("queue?uri=" + track.uri) }
                }.tint(.green)
            }
            .sensoryFeedback(.success, trigger: added)
    }
}

extension View {
    func swipeToQueue(_ track: Track) -> some View { modifier(SwipeToQueue(track: track)) }
}

/// Curtidas separadas pela década de lançamento do álbum.
struct TimeMachine: View {
    @Environment(Spotify.self) private var spotify

    private var decades: [(year: Int, tracks: [Track])] {
        let dated = spotify.liked.compactMap { track -> (Int, Track)? in
            guard !track.uri.hasPrefix("spotify:local:"),
                  let date = track.album?.release_date, let year = Int(date.prefix(4)), year > 1900 else { return nil }
            return (year / 10 * 10, track)
        }
        return Dictionary(grouping: dated, by: \.0)
            .map { (year: $0.key, tracks: $0.value.map(\.1)) }
            .sorted { $0.year < $1.year }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if spotify.loadingLiked { Text("Ainda carregando as curtidas…").foregroundStyle(.secondary) }
                if let m = spotify.message { Text(m).font(.footnote) }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible())], spacing: 18) {
                    ForEach(decades, id: \.year) { decade in
                        NavigationLink {
                            DecadeView(year: decade.year, tracks: decade.tracks)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                DecadeCover(year: decade.year, tracks: decade.tracks)
                                Text("\(decade.tracks.count) \(decade.tracks.count == 1 ? "música" : "músicas")")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(Press())
                        .accessibilityLabel("Abrir anos \(decade.year)")
                    }
                }
            }.padding()
        }
        .background { Backdrop() }
        .navigationTitle("Máquina do tempo")
    }
}

/// Capa de um álbum da própria década: o que tem mais músicas curtidas.
struct DecadeCover: View {
    let year: Int
    let tracks: [Track]

    private var art: URL? {
        let albums = Dictionary(grouping: tracks.filter { $0.album?.images?.first != nil }) { $0.album?.uri ?? $0.uri }
        let top = albums.max { ($0.value.count, $0.key) < ($1.value.count, $1.key) }
        return top?.value.first?.album?.images?.first?.url
    }

    var body: some View {
        Color.gray.opacity(0.2)
            .aspectRatio(1, contentMode: .fit)
            .overlay { AsyncImage(url: art) { $0.resizable().scaledToFill() } placeholder: { Color.clear } }
            .overlay { LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom) }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: -2) {
                    Text("ANOS").font(.caption2.weight(.semibold)).tracking(2)
                    Text(String(year)).font(.title.bold())
                }
                .foregroundStyle(.white).padding(12)
            }
            .clipShape(.rect(cornerRadius: 16))
    }
}

struct DecadeView: View {
    @Environment(Spotify.self) private var spotify
    let year: Int
    let tracks: [Track]

    /// O Spotify recusa filas enormes: manda 100 por vez.
    private func play(_ list: some Sequence<Track>) {
        let uris = Array(list.lazy.map(\.uri).prefix(100))
        Task { await spotify.play(tracks: uris) }
    }

    var body: some View {
        List {
            VStack(spacing: 14) {
                DecadeCover(year: year, tracks: tracks).frame(width: 220)
                HStack(spacing: 12) {
                    Button("Tocar", systemImage: "play.fill") { play(tracks) }.buttonStyle(.glassProminent)
                    Button("Aleatório", systemImage: "shuffle") { play(tracks.shuffled()) }.buttonStyle(.glass)
                }
                if let m = spotify.message { Text(m).font(.footnote) }
            }
            .frame(maxWidth: .infinity)
            .listRowBackground(Color.clear).listRowSeparator(.hidden)
            ForEach(Array(tracks.enumerated()), id: \.offset) { index, track in
                Button { play(tracks[index...]) } label: {
                    HStack(spacing: 12) {
                        Cover(url: track.album?.images?.first?.url, radius: 6).frame(width: 48)
                        VStack(alignment: .leading) {
                            Text(track.name).lineLimit(1)
                            Text(track.artists.map(\.name).joined(separator: ", "))
                                .font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }.contentShape(.rect)
                }
                .buttonStyle(.plain).listRowBackground(Color.clear)
                .addToPlaylist(track)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background { Backdrop() }
        .navigationTitle("Anos \(year)")
        .navigationBarTitleDisplayMode(.inline)
    }
}

let likeIcons: [(name: String, symbol: String)] = [
    ("Coração", "heart.fill"), ("Estrela", "star.fill"), ("Fogo", "flame.fill"),
    ("Nota musical", "music.note"), ("Brilho", "sparkles"), ("Raio", "bolt.fill")
]

/// Símbolo que salta no lugar do toque, com um anel e pedacinhos voando.
struct LikeBurst: View {
    let trigger: Int
    let point: CGPoint
    @AppStorage("likeIcon") private var icon = "heart.fill"
    @AppStorage("likeColor") private var color = "Degradê"
    @AppStorage("coverHue") private var hue = 0.0
    @AppStorage("coverSat") private var sat = 0.0

    private struct Frame {
        var scale = 0.2
        var opacity = 0.0
        var tilt = -25.0
        var rise = 0.0
        var spread = 0.0
    }

    private var fill: AnyShapeStyle {
        switch color {
        case "Degradê": return AnyShapeStyle(LinearGradient(colors: [.pink, .purple, .orange], startPoint: .topLeading, endPoint: .bottomTrailing))
        case "Capa": return AnyShapeStyle(coverColor(hue, sat, 1))
        case "Branco": return AnyShapeStyle(Color.white)
        default: return AnyShapeStyle(accentColors[color] ?? .pink)
        }
    }

    var body: some View {
        Color.clear
            .keyframeAnimator(initialValue: Frame(), trigger: trigger) { base, frame in
                base.overlay {
                    ZStack {
                        Circle().stroke(fill, lineWidth: 4)
                            .frame(width: 60 + 180 * frame.spread, height: 60 + 180 * frame.spread)
                            .opacity(1 - frame.spread)
                        ForEach(0..<10, id: \.self) { i in
                            let angle = Double(i) / 10 * 2 * Double.pi
                            let far = (i % 2 == 0 ? 130.0 : 95.0) * frame.spread
                            Image(systemName: icon).font(.system(size: i % 2 == 0 ? 22 : 14))
                                .foregroundStyle(fill)
                                .offset(x: cos(angle) * far, y: sin(angle) * far)
                                .opacity(1 - frame.spread * 0.8)
                        }
                        Image(systemName: icon).font(.system(size: 104))
                            .foregroundStyle(fill)
                            .shadow(color: .black.opacity(0.35), radius: 14, y: 8)
                            .scaleEffect(frame.scale)
                            .rotationEffect(.degrees(frame.tilt))
                    }
                    .opacity(frame.opacity)
                    .position(x: point.x, y: point.y + frame.rise)
                }
            } keyframes: { _ in
                KeyframeTrack(\.opacity) {
                    LinearKeyframe(1, duration: 0.08)
                    LinearKeyframe(1, duration: 0.65)
                    LinearKeyframe(0, duration: 0.3)
                }
                KeyframeTrack(\.scale) {
                    SpringKeyframe(1.25, duration: 0.25, spring: .bouncy)
                    SpringKeyframe(1, duration: 0.45, spring: .bouncy)
                    CubicKeyframe(0.7, duration: 0.33)
                }
                KeyframeTrack(\.tilt) {
                    SpringKeyframe(12, duration: 0.25, spring: .bouncy)
                    SpringKeyframe(0, duration: 0.4, spring: .bouncy)
                }
                KeyframeTrack(\.rise) {
                    LinearKeyframe(0, duration: 0.65)
                    CubicKeyframe(-90, duration: 0.38)
                }
                KeyframeTrack(\.spread) {
                    CubicKeyframe(1, duration: 0.7)
                    LinearKeyframe(1, duration: 0.33)
                }
            }
            .allowsHitTesting(false)
    }
}

/// Álbuns e singles dos artistas seguidos que saíram nos últimos 90 dias.
struct Radar: View {
    @Environment(Spotify.self) private var spotify
    @State private var checked = 0
    @State private var loading = false

    var body: some View {
        List {
            if loading {
                ProgressView("Olhando \(checked) de \(spotify.followed.count) artistas…", value: Double(checked), total: Double(max(spotify.followed.count, 1)))
                    .listRowBackground(Color.clear)
            } else if spotify.releases.isEmpty {
                Text(spotify.followed.isEmpty ? "Siga alguns artistas para ver os lançamentos aqui."
                     : "Nada novo nos últimos 90 dias, ou o Spotify não respondeu. Puxe para tentar de novo.")
                    .listRowBackground(Color.clear)
            }
            ForEach(spotify.releases, id: \.uri) { album in
                NavigationLink {
                    Detail(item: Item(id: album.uri, name: album.name, detail: album.artists?.first?.name ?? "", url: album.images?.first?.url))
                } label: {
                    HStack(spacing: 12) {
                        Cover(url: album.images?.first?.url, radius: 8).frame(width: 64)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(album.name).bold().lineLimit(1)
                            Text(album.artists?.first?.name ?? "").font(.footnote).lineLimit(1)
                            Text((album.album_type == "single" ? "Single • " : "Álbum • ") + pretty(album.release_date))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }.listRowBackground(Color.clear)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background { Backdrop() }
        .navigationTitle("Lançamentos")
        .task { if spotify.releases.isEmpty { await scan() } }
        .refreshable { await scan() }
    }

    private func pretty(_ date: String?) -> String {
        (date ?? "").split(separator: "-").reversed().joined(separator: "/")
    }

    private func scan() async {
        if loading { return }
        loading = true
        defer { loading = false }
        checked = 0
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd"
        let limit = format.string(from: Date.now.addingTimeInterval(-90 * 86400))
        var found: [String: Album] = [:]
        for artist in spotify.followed {
            for group in ["album", "single"] {
                for album in await spotify.albums(of: artist.uri, groups: group, pages: 1) where (album.release_date ?? "") >= limit {
                    found[album.uri] = album
                }
                // Pausa curta para não estourar o limite de pedidos do Spotify.
                try? await Task.sleep(for: .milliseconds(250))
                if Task.isCancelled { return }
            }
            checked += 1
        }
        spotify.releases = found.values.sorted { ($0.release_date ?? "") > ($1.release_date ?? "") }
    }
}

/// Músicas curtidas nesta mesma semana em anos anteriores.
struct OnThisDay: View {
    @Environment(Spotify.self) private var spotify

    private var groups: [(years: Int, tracks: [Track])] {
        let parser = ISO8601DateFormatter()
        let dated = spotify.liked.compactMap { track in
            spotify.likedDates[track.uri].flatMap { parser.date(from: $0) }.map { (track: track, date: $0) }
        }
        return (1...20).compactMap { years in
            guard let day = Calendar.current.date(byAdding: .year, value: -years, to: .now) else { return nil }
            let tracks = dated.filter { abs($0.date.timeIntervalSince(day)) <= 3.5 * 86400 }.map(\.track)
            return tracks.isEmpty ? nil : (years: years, tracks: tracks)
        }
    }

    var body: some View {
        let found = groups
        List {
            if spotify.loadingLiked { Text("Ainda carregando as curtidas…").listRowBackground(Color.clear) }
            else if found.isEmpty { Text("Você não curtiu nada nesta semana em anos anteriores.").listRowBackground(Color.clear) }
            if let m = spotify.message { Text(m).font(.footnote).listRowBackground(Color.clear) }
            ForEach(found, id: \.years) { group in
                Section("Há \(group.years) \(group.years == 1 ? "ano" : "anos")") {
                    ForEach(Array(group.tracks.enumerated()), id: \.offset) { index, track in
                        Button {
                            spotify.preview(track)
                            Task { await spotify.play(tracks: Array(group.tracks[index...].prefix(100).map(\.uri))) }
                        } label: {
                            HStack(spacing: 12) {
                                Cover(url: track.album?.images?.first?.url, radius: 6).frame(width: 48)
                                VStack(alignment: .leading) {
                                    Text(track.name).lineLimit(1)
                                    Text(track.artists.map(\.name).joined(separator: ", ")).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer(minLength: 0)
                            }.contentShape(.rect)
                        }
                        .buttonStyle(PressStyle()).listRowBackground(Color.clear)
                        .swipeToQueue(track)
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background { Backdrop() }
        .navigationTitle("Neste dia")
    }
}

/// Capa viva: inclina junto com o celular e ganha um reflexo holográfico.
struct Holo: ViewModifier {
    @State private var motion = CMMotionManager()
    @State private var start: (roll: Double, pitch: Double)?
    @State private var x = 0.0
    @State private var y = 0.0
    @AppStorage("holo") private var on = true
    @Environment(\.accessibilityReduceMotion) private var still

    func body(content: Content) -> some View {
        content
            .overlay {
                if on && !still {
                    LinearGradient(colors: [.clear, .pink, .yellow, .mint, .cyan, .purple, .clear],
                                   startPoint: UnitPoint(x: x - 0.4, y: y - 0.4), endPoint: UnitPoint(x: x + 1.4, y: y + 1.4))
                        .opacity(min(0.35, (abs(x) + abs(y)) * 0.35))
                        .blendMode(.screen)
                        .allowsHitTesting(false)
                }
            }
            .compositingGroup()
            .rotation3DEffect(.degrees(still || !on ? 0 : x * 14), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
            .rotation3DEffect(.degrees(still || !on ? 0 : -y * 14), axis: (x: 1, y: 0, z: 0), perspective: 0.6)
            .onAppear {
                guard on, !still, motion.isDeviceMotionAvailable else { return }
                motion.deviceMotionUpdateInterval = 1.0 / 30
                motion.startDeviceMotionUpdates(to: .main) { data, _ in
                    guard let now = data?.attitude else { return }
                    if start == nil { start = (now.roll, now.pitch) }
                    guard let base = start else { return }
                    x = x * 0.8 + max(-1, min(1, (now.roll - base.roll) * 2)) * 0.2
                    y = y * 0.8 + max(-1, min(1, (now.pitch - base.pitch) * 2)) * 0.2
                }
            }
            .onDisappear { motion.stopDeviceMotionUpdates(); start = nil; x = 0; y = 0 }
    }
}

/// Letra em tela deitada: a palavra cantada salta, gigante.
struct LyricsStage: View {
    @Environment(Spotify.self) private var spotify
    @AppStorage("lyricOffset") private var offset = 0.0
    @State private var lines: [Line] = []
    @State private var loading = true

    /// A palavra do momento. Sem tempo por palavra, reparte a linha pelo tamanho de cada uma.
    private func moment(at time: Double) -> (id: String, word: String, line: String) {
        guard let i = lines.lastIndex(where: { $0.time <= time }), !lines[i].text.isEmpty else { return ("pausa", "♪", "") }
        let line = lines[i]
        let words = line.text.split(separator: " ").map(String.init)
        guard !words.isEmpty else { return ("pausa", "♪", "") }
        var index = 0
        if !line.words.isEmpty {
            let done = line.words.last { $0.start <= time }.map { $0.offset } ?? 0
            var seen = 0
            for (n, word) in words.enumerated() {
                if seen <= done { index = n }
                seen += word.count + 1
            }
        } else {
            let next = i + 1 < lines.count ? lines[i + 1].time : line.time + 4
            let length = max(0.5, min(next - line.time, Double(line.text.count) * 0.12))
            let sung = (time - line.time) / length * Double(line.text.count)
            var seen = 0
            for (n, word) in words.enumerated() {
                if Double(seen) <= sung { index = n }
                seen += word.count + 1
            }
        }
        return ("\(i)-\(index)", words[index], line.text)
    }

    var body: some View {
        let track = spotify.now?.item
        TimelineView(.animation(paused: spotify.now?.is_playing != true)) { frame in
            let playing = spotify.now?.is_playing == true
            let time = Double(spotify.now?.progress_ms ?? 0) / 1000
                + (playing ? max(0, frame.date.timeIntervalSince(spotify.fetched)) : 0) + offset
                + UserDefaults.standard.double(forKey: "nudge." + (track?.uri ?? ""))
            let now = moment(at: time)
            VStack(spacing: 16) {
                ZStack {
                    Text(lines.isEmpty ? (loading ? "…" : "Sem letra") : now.word)
                        .font(.system(size: 120, weight: .black, design: .rounded))
                        .lineLimit(1).minimumScaleFactor(0.3)
                        .id(now.id)
                        .transition(.asymmetric(insertion: .scale(scale: 0.4).combined(with: .opacity),
                                                removal: .scale(scale: 1.5).combined(with: .opacity)))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(.spring(response: 0.25, dampingFraction: 0.6), value: now.id)
                Text(now.line).font(.title3).foregroundStyle(.white.opacity(0.5)).lineLimit(1).minimumScaleFactor(0.6)
            }
        }
        .background {
            AsyncImage(url: track?.album?.images?.first?.url) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
                .blur(radius: 70).opacity(0.4).ignoresSafeArea()
        }
        .task(id: track?.uri) {
            lines = []; loading = true
            if let track { lines = await spotify.lyrics(for: track) }
            loading = false
        }
    }
}

/// Estante de discos: folheie as capas e toque em uma para pôr no toca-discos.
struct Shelf: View {
    @Environment(Spotify.self) private var spotify
    @State private var chosen: Album?

    var body: some View {
        VStack(spacing: 24) {
            if spotify.albums.isEmpty { Text("Salve álbuns no Spotify para encher a estante.").padding() }
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: -40) {
                    ForEach(spotify.albums, id: \.uri) { album in
                        Button {
                            withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) { chosen = album }
                            Task { await spotify.play(context: album.uri) }
                        } label: {
                            Cover(url: album.images?.first?.url, radius: 4)
                                .frame(width: 210)
                                .shadow(color: .black.opacity(0.6), radius: 10, x: -6)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Tocar \(album.name)")
                        .scrollTransition(axis: .horizontal) { view, phase in
                            view.rotation3DEffect(.degrees(phase.value * -55), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
                                .scaleEffect(phase.isIdentity ? 1 : 0.82)
                        }
                    }
                }.scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .contentMargins(.horizontal, 90, for: .scrollContent)
            .frame(height: 250)
            if let chosen {
                Vinyl(url: chosen.images?.first?.url)
                    .frame(maxWidth: 300)
                    .id(chosen.uri)
                    .transition(.move(edge: .top).combined(with: .scale(scale: 0.6)).combined(with: .opacity))
                VStack {
                    Text(chosen.name).font(.headline).lineLimit(1)
                    Text(chosen.artists?.first?.name ?? "").foregroundStyle(.secondary)
                }.padding(.horizontal)
            } else {
                Text("Puxe um disco").foregroundStyle(.secondary)
            }
            if let m = spotify.message { Text(m).font(.footnote).padding(.horizontal) }
            Spacer(minLength: 0)
        }
        .padding(.top)
        .frame(maxWidth: .infinity)
        .background { Backdrop() }
        .navigationTitle("Estante de discos")
        .navigationBarTitleDisplayMode(.inline)
    }
}
