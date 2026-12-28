import SwiftUI
import AuthenticationServices

@main struct SpotApp: App {
    @State private var spotify = Spotify()
    var body: some Scene {
        WindowGroup { Root().environment(spotify).tint(.pink).preferredColorScheme(.dark) }
    }
}

struct Root: View {
    @Environment(Spotify.self) private var spotify
    @Environment(\.webAuthenticationSession) private var session
    @State private var showPlayer = false

    var body: some View {
        if spotify.loggedIn {
            TabView {
                Tab("Início", systemImage: "house.fill") { Home() }
                Tab("Biblioteca", systemImage: "music.note.list") { Library() }
                Tab(role: .search) { Search() }
            }
            .tabViewBottomAccessory { MiniPlayer().onTapGesture { showPlayer = true } }
            .tabBarMinimizeBehavior(.onScrollDown)
            .sheet(isPresented: $showPlayer) { NowPlaying().presentationDragIndicator(.visible) }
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
