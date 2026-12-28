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

    var body: some View {
        if spotify.loggedIn {
            TabView {
                Tab("Início", systemImage: "house.fill") { Home() }
                Tab("Buscar", systemImage: "magnifyingglass") { Search() }
                Tab("Podcasts", systemImage: "mic.fill") { Podcasts() }
                Tab("Sua Biblioteca", systemImage: "books.vertical.fill") { Library() }
            }
            .sensoryFeedback(.selection, trigger: spotify.now?.item?.uri)
            .tabViewBottomAccessory { MiniPlayer().onTapGesture { showPlayer = true } }
            .tabBarMinimizeBehavior(.onScrollDown)
            .tint(accentColors[accent] ?? .pink)
            .onChange(of: awake, initial: true) { _, on in UIApplication.shared.isIdleTimerDisabled = on }
            .sheet(isPresented: $showPlayer) { NowPlaying() }
            .task {
                await spotify.load()
                while !Task.isCancelled {
                    await spotify.refresh()
                    try? await Task.sleep(for: .seconds(3))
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
