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

struct Home: View {
    @Environment(Spotify.self) private var spotify
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    if let m = spotify.message { Text(m).foregroundStyle(.secondary) }
                    shelf("Seus álbuns", spotify.albums.map { ($0.uri, $0.name, $0.images?.first?.url) }, width: 240)
                    shelf("Suas playlists", spotify.playlists.map { ($0.uri, $0.name, $0.images?.first?.url) }, width: 160)
                }.padding()
            }
            .navigationTitle("Início")
            .toolbar { Button("Sair") { spotify.logout() } }
            .refreshable { await spotify.load() }
        }
    }

    private func shelf(_ title: String, _ items: [(String, String, URL?)], width: CGFloat) -> some View {
        VStack(alignment: .leading) {
            Text(title).font(.title2.bold())
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(items, id: \.0) { uri, name, url in
                        Button { Task { await spotify.play(context: uri) } } label: {
                            VStack(alignment: .leading) {
                                Cover(url: url)
                                Text(name).font(.subheadline).lineLimit(1)
                            }.frame(width: width)
                        }.buttonStyle(.plain)
                    }
                }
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
    var body: some View {
        let track = spotify.now?.item
        let art = track?.album?.images?.first?.url
        let playing = spotify.now?.is_playing == true
        VStack(spacing: 28) {
            Cover(url: art, radius: 16)
                .scaleEffect(playing ? 1 : 0.82)
                .shadow(radius: 24, y: 12)
                .animation(.spring(duration: 0.45), value: playing)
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
