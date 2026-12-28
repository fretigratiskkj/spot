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
                    Avatar(size: 32)
                }.accessibilityLabel("Perfil")
            }
            .sheet(isPresented: $profile) { Profile() }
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
                            Button { Task { await spotify.play(context: item.id) } } label: { card(item) }.buttonStyle(.plain)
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
    @AppStorage("nick") private var nick = ""
    @AppStorage("photo") private var photo = Data()
    @State private var picked: PhotosPickerItem?
    @AppStorage("blurArt") private var blurArt = true
    @AppStorage("corner") private var corner = 10.0
    @AppStorage("accent") private var accent = "Rosa"
    @AppStorage("awake") private var awake = false
    @AppStorage("blur") private var blur = 90.0
    @AppStorage("strength") private var strength = 0.35
    @AppStorage("grid") private var grid = false
    @AppStorage("lyricSize") private var lyricSize = 22.0
    @AppStorage("lyricOffset") private var lyricOffset = 0.0
    @Environment(\.openURL) private var openURL

    var body: some View {
        Form {
            Section {
                HStack(spacing: 16) {
                    Avatar(size: 72)
                    Text(nick.isEmpty ? spotify.me?.display_name ?? "Sua conta" : nick).font(.title2.bold())
                }
                TextField("Nome no Spot", text: $nick)
                PhotosPicker("Trocar foto no Spot", selection: $picked, matching: .images)
                Button("Voltar ao nome e foto do Spotify") { nick = ""; photo = Data() }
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
        .onChange(of: picked) { _, choice in
            Task {
                guard let data = try? await choice?.loadTransferable(type: Data.self), let image = UIImage(data: data),
                      let small = await image.byPreparingThumbnail(ofSize: CGSize(width: 300, height: 300 * image.size.height / image.size.width)),
                      let jpeg = small.jpegData(compressionQuality: 0.8) else { return }
                photo = jpeg
            }
        }
    }
}

struct Search: View {
    @Environment(Spotify.self) private var spotify
    @State private var text = ""
    @State private var results: [Track] = []
    var body: some View {
        NavigationStack {
            List(results, id: \.uri) { track in
                Button { Task { await spotify.play(tracks: [track.uri]) } } label: {
                    HStack(spacing: 12) {
                        Cover(url: track.album?.images?.first?.url, radius: 6).frame(width: 48)
                        VStack(alignment: .leading) {
                            Text(track.name).lineLimit(1)
                            Text(track.artists.map(\.name).joined(separator: ", ")).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }.buttonStyle(.plain).addToPlaylist(track)
            }
            .navigationTitle("Buscar")
            .searchable(text: $text, prompt: "Músicas e artistas")
            .task(id: text) {
                try? await Task.sleep(for: .milliseconds(400))
                if !Task.isCancelled { results = text.isEmpty ? [] : await spotify.search(text) }
            }
        }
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
                                Button { Task { await spotify.play(context: item.id) } } label: { cell(item) }.buttonStyle(.plain)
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
    var body: some View {
            List(Array(spotify.liked.enumerated()), id: \.offset) { index, track in
                Button {
                    Task { await spotify.play(tracks: spotify.liked[index...].map(\.uri)) }
                } label: {
                    HStack(spacing: 12) {
                        Cover(url: track.album?.images?.first?.url, radius: 6).frame(width: 48)
                        VStack(alignment: .leading) {
                            Text(track.name).lineLimit(1)
                            Text(track.artists.map(\.name).joined(separator: ", "))
                                .font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                }.buttonStyle(.plain).addToPlaylist(track)
            }
            .listStyle(.plain)
            .navigationTitle("Músicas curtidas")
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
    var body: some View {
        let track = spotify.now?.item
        let art = track?.album?.images?.first?.url
        let playing = spotify.now?.is_playing == true
        VStack(spacing: 28) {
            if showLyrics {
                LyricsView()
            } else {
              Cover(url: art, radius: 16)
                .scaleEffect(playing ? 1 : 0.82)
                .shadow(radius: 24, y: 12)
                .animation(.spring(duration: 0.45), value: playing)
            }
            Button(showLyrics ? "Mostrar capa" : "Letra", systemImage: "quote.bubble") { showLyrics.toggle() }
            VStack(alignment: .leading) {
                Text(track?.name ?? "Nada tocando").font(.title2.bold()).lineLimit(1)
                Text(track?.artists.map(\.name).joined(separator: ", ") ?? "").foregroundStyle(.secondary).lineLimit(1)
            }.frame(maxWidth: .infinity, alignment: .leading)
            ProgressView(value: min(Double(spotify.now?.progress_ms ?? 0), Double(track?.duration_ms ?? 1)),
                         total: Double(max(track?.duration_ms ?? 1, 1)))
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
    let item: Item
    @State private var tracks: [Track]?
    @State private var loading = true
    @State private var renaming = false
    @State private var newName = ""
    @State private var title: String?
    private var editable: Bool { item.id.contains(":playlist:") }

    var body: some View {
        List {
            VStack(spacing: 12) {
                Cover(url: item.url, radius: 14).frame(width: 220)
                Text(title ?? item.name).font(.title2.bold()).multilineTextAlignment(.center)
                if let m = spotify.message { Text(m).font(.footnote) }
                Button("Tocar", systemImage: "play.fill") { Task { await spotify.play(context: item.id) } }
                    .buttonStyle(.glassProminent)
            }
            .frame(maxWidth: .infinity)
            .listRowBackground(Color.clear)
            if loading { ProgressView() }
            else if tracks == nil { Text("O Spotify não libera a lista desta playlist, mas dá para tocar.") }
            ForEach(Array((tracks ?? []).enumerated()), id: \.offset) { index, track in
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
            .onDelete(perform: editable ? remove : nil)
            .onMove(perform: editable ? move : nil)
        }
        .toolbar {
            if editable {
                Button("Renomear", systemImage: "pencil") { newName = title ?? item.name; renaming = true }
                EditButton()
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
    /// O LRCLIB só marca o início de cada linha, então o avanço por letra é estimado.
    private func sung(_ line: Line, at position: Double) -> AttributedString {
        let next = lines.first { $0.time > line.time }?.time ?? line.time + 5
        let length = max(0.3, min(next - line.time, Double(line.text.count) * 0.09 + 0.5))
        let done = Int(Double(line.text.count) * min(1, max(0, (position - line.time) / length)))
        var head = AttributedString(String(line.text.prefix(done)))
        var tail = AttributedString(String(line.text.dropFirst(done)))
        head.foregroundColor = .white
        tail.foregroundColor = .white.opacity(0.35)
        return head + tail
    }

    @Environment(Spotify.self) private var spotify
    @State private var lines: [Line] = []
    @AppStorage("lyricSize") private var lyricSize = 22.0
    @AppStorage("lyricOffset") private var lyricOffset = 0.0

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.05)) { time in
            let playing = spotify.now?.is_playing == true
            let position = Double(spotify.now?.progress_ms ?? 0) / 1000
                + (playing ? time.date.timeIntervalSince(spotify.fetched) : 0) + lyricOffset
            let current = lines.last { $0.time <= position }?.id
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 18) {
                        if lines.isEmpty { Text("Sem letra sincronizada.").foregroundStyle(.secondary) }
                        ForEach(lines) { line in
                            Text(line.id == current ? sung(line, at: position) : AttributedString(line.text))
                                .font(.system(size: lyricSize, weight: .bold))
                                .opacity(line.id == current ? 1 : 0.35)
                                .id(line.id)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
                .onChange(of: current) { _, id in
                    if let id { withAnimation { proxy.scrollTo(id, anchor: .center) } }
                }
            }
        }
        .task(id: spotify.now?.item?.uri) {
            lines = []
            if let track = spotify.now?.item { lines = await spotify.lyrics(for: track) }
        }
    }
}

struct Avatar: View {
    @Environment(Spotify.self) private var spotify
    @AppStorage("photo") private var photo = Data()
    let size: CGFloat
    var body: some View {
        if let image = UIImage(data: photo) {
            Image(uiImage: image).resizable().scaledToFill().frame(width: size, height: size).clipShape(.circle)
        } else {
            Cover(url: spotify.me?.images?.first?.url, radius: size / 2).frame(width: size)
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
