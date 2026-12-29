import SwiftUI
import AuthenticationServices

@main struct SpotApp: App {
    @State private var spotify = Spotify()
    var body: some Scene {
        WindowGroup { Root().environment(spotify).preferredColorScheme(.dark) }
    }
}

struct Root: View {
    @Environment(Spotify.self) private var spotify
    @Environment(\.webAuthenticationSession) private var session
    @State private var showPlayer = false
    @AppStorage("accent") private var accent = "Rosa"
    @AppStorage("awake") private var awake = false
    @AppStorage("coverColors") private var coverColors = false
    @AppStorage("coverHue") private var hue = 0.0
    @AppStorage("coverSat") private var sat = 0.0

    var body: some View {
        if spotify.loggedIn {
            TabView {
                Tab("Início", systemImage: "house.fill") { Home() }
                Tab("Podcasts", systemImage: "mic.fill") { Podcasts() }
                Tab("Biblioteca", systemImage: "music.note.square.stack.fill") { Library() }
                Tab("Buscar", systemImage: "magnifyingglass") { Search() }
            }
            .sensoryFeedback(.selection, trigger: spotify.now?.item?.uri)
            .tabViewBottomAccessory { MiniPlayer().onTapGesture { showPlayer = true } }
            .tint(coverColors ? coverColor(hue, sat, 1) : accentColors[accent] ?? .pink)
            .task(id: spotify.now?.item?.album?.images?.first?.url) {
                guard let art = spotify.now?.item?.album?.images?.first?.url,
                      let color = await averageColor(art), !Task.isCancelled else { return }
                var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, alpha: CGFloat = 0
                color.getHue(&h, saturation: &s, brightness: &b, alpha: &alpha)
                withAnimation(.smooth(duration: 0.8)) { hue = h; sat = s }
            }
            .onChange(of: awake, initial: true) { _, on in UIApplication.shared.isIdleTimerDisabled = on }
            .sheet(isPresented: $showPlayer) { NowPlaying() }
            .task {
                await spotify.load()
                while !Task.isCancelled {
                    await spotify.refresh()
                    try? await Task.sleep(for: .seconds(spotify.nextPoll))
                }
            }
        } else {
            VStack(spacing: 20) {
                Text("Spot").font(.system(size: 64, weight: .heavy))
                Button("Entrar com Spotify") { Task { await spotify.login(session) } }
                    .buttonStyle(.glassProminent).controlSize(.large)
                if let m = spotify.message { Text(m).multilineTextAlignment(.center) }
            }.padding()
        }
    }
}
