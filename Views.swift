import SwiftUI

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
    var body: some View {
        ZStack {
            Color(red: 0.21, green: 0.2, blue: 0.25)
            if blurArt {
                AsyncImage(url: spotify.now?.item?.album?.images?.first?.url) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
                    .blur(radius: 90).opacity(0.35)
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
    @AppStorage("blurArt") private var blurArt = true
    @AppStorage("corner") private var corner = 10.0

    var body: some View {
        Form {
            Section {
                HStack(spacing: 16) {
                    Cover(url: spotify.me?.images?.first?.url, radius: 36).frame(width: 72)
                    Text(spotify.me?.display_name ?? "Sua conta").font(.title2.bold())
                }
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
                LabeledContent("Cantos") { Slider(value: $corner, in: 0...24) }
            }
            if let m = spotify.message { Text(m) }
        }
        .task { await spotify.loadDevices() }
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
                }.buttonStyle(.plain)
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

struct Library: View {
    @Environment(Spotify.self) private var spotify
    var body: some View {
        NavigationStack {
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
                }.buttonStyle(.plain)
            }
            .listStyle(.plain)
            .navigationTitle("Músicas curtidas")
            .refreshable { await spotify.load() }
        }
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

    var body: some View {
        List {
            VStack(spacing: 12) {
                Cover(url: item.url, radius: 14).frame(width: 220)
                Text(item.name).font(.title2.bold()).multilineTextAlignment(.center)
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
                }.buttonStyle(.plain).listRowBackground(Color.clear)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background { Backdrop() }
        .task { tracks = await spotify.tracks(of: item.id); loading = false }
    }
}

struct LyricsView: View {
    @Environment(Spotify.self) private var spotify
    @State private var lines: [Line] = []

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.3)) { time in
            let playing = spotify.now?.is_playing == true
            let position = Double(spotify.now?.progress_ms ?? 0) / 1000
                + (playing ? time.date.timeIntervalSince(spotify.fetched) : 0)
            let current = lines.last { $0.time <= position }?.id
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 18) {
                        if lines.isEmpty { Text("Sem letra sincronizada.").foregroundStyle(.secondary) }
                        ForEach(lines) { line in
                            Text(line.text).font(.title2.bold())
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
