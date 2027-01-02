import SwiftUI
import AuthenticationServices
import AppIntents

@main struct SpotApp: App {
    @UIApplicationDelegateAdaptor(Orientation.self) private var orientation
    @State private var spotify = Spotify()
    var body: some Scene {
        WindowGroup { Root().environment(spotify).preferredColorScheme(.dark) }
    }
}

struct Root: View {
    @Environment(Spotify.self) private var spotify
    @Environment(\.webAuthenticationSession) private var session
    @Environment(\.scenePhase) private var phase
    @State private var showPlayer = false
    @State private var tab = "home"
    @State private var showLiked = false
    private let router = Router.shared
    @State private var shakes = 0
    @AppStorage("shake") private var shake = false
    @AppStorage("accent") private var accent = "Rosa"
    @AppStorage("awake") private var awake = false
    @AppStorage("coverColors") private var coverColors = false
    @AppStorage("coverHue") private var hue = 0.0
    @AppStorage("coverSat") private var sat = 0.0

    private var tintColor: Color {
        if coverColors { return coverColor(hue, sat, 1) }
        return accentColors[accent] ?? Color.pink
    }

    var body: some View {
        if spotify.loggedIn {
            TabView(selection: $tab) {
                Tab("Início", systemImage: "house.fill", value: "home") { Home() }
                Tab("Podcasts", systemImage: "mic.fill", value: "podcasts") { Podcasts() }
                Tab("Biblioteca", systemImage: "music.note.square.stack.fill", value: "library") { Library() }
                Tab("Buscar", systemImage: "magnifyingglass", value: "search") { Search() }
            }
            .onChange(of: router.pending, initial: true) { run() }
            .onChange(of: phase) { _, new in if new == .active { Task { await spotify.resume() } } }
            .sheet(isPresented: $showLiked) { NavigationStack { Liked() } }
            .sensoryFeedback(.selection, trigger: spotify.now?.item?.uri)
            .tabViewBottomAccessory { MiniPlayer().onTapGesture { showPlayer = true } }
            .tint(tintColor)
            .task(id: spotify.now?.item?.album?.images?.first?.url) {
                guard let art = spotify.now?.item?.album?.images?.first?.url,
                      let color = await averageColor(art), !Task.isCancelled else { return }
                var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, alpha: CGFloat = 0
                color.getHue(&h, saturation: &s, brightness: &b, alpha: &alpha)
                withAnimation(.smooth(duration: 0.8)) { hue = h; sat = s }
            }
            .onChange(of: awake, initial: true) { _, on in UIApplication.shared.isIdleTimerDisabled = on }
            .sheet(isPresented: $showPlayer) { NowPlaying() }
            .onReceive(NotificationCenter.default.publisher(for: .shaken)) { _ in
                guard shake, spotify.now?.is_playing == true else { return }
                shakes += 1
                Task { await spotify.command("next") }
            }
            .sensoryFeedback(.impact(weight: .heavy), trigger: shakes)
            .task {
                await spotify.load(force: false)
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

    /// Pedido vindo do ícone do app, da Siri ou dos Atalhos.
    private func run() {
        guard let action = router.pending else { return }
        router.pending = nil
        showPlayer = false
        showLiked = false
        switch action {
        case .liked: showLiked = true
        case .search: tab = "search"
        case .shuffle:
            let uris = spotify.liked.map(\.uri).filter { !$0.hasPrefix("spotify:local:") }.shuffled()
            if !uris.isEmpty { Task { await spotify.play(tracks: Array(uris.prefix(100))) } }
        }
    }
}

enum Shortcut: String { case liked, search, shuffle }

@MainActor @Observable final class Router {
    static let shared = Router()
    var pending: Shortcut?
    func open(_ item: UIApplicationShortcutItem) { pending = Shortcut(rawValue: item.type) }
}

/// Recebe o toque nas opções que aparecem ao segurar o ícone.
final class Scenes: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        if let item = options.shortcutItem { Router.shared.open(item) }
    }

    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        Router.shared.open(shortcutItem)
        completionHandler(true)
    }
}

struct ShuffleLikedIntent: AppIntent {
    static var title: LocalizedStringResource = "Tocar curtidas no aleatório"
    static var openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { Router.shared.pending = .shuffle; return .result() }
}

struct OpenLikedIntent: AppIntent {
    static var title: LocalizedStringResource = "Abrir curtidas"
    static var openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { Router.shared.pending = .liked; return .result() }
}

struct OpenSearchIntent: AppIntent {
    static var title: LocalizedStringResource = "Buscar música"
    static var openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { Router.shared.pending = .search; return .result() }
}

struct SpotShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: ShuffleLikedIntent(), phrases: ["Tocar minhas curtidas no \(.applicationName)"],
                    shortTitle: "Aleatório", systemImageName: "shuffle")
        AppShortcut(intent: OpenLikedIntent(), phrases: ["Abrir curtidas no \(.applicationName)"],
                    shortTitle: "Curtidas", systemImageName: "heart.fill")
        AppShortcut(intent: OpenSearchIntent(), phrases: ["Buscar no \(.applicationName)"],
                    shortTitle: "Buscar", systemImageName: "magnifyingglass")
    }
}

/// O app fica em pé, a não ser enquanto uma tela deitada está aberta.
final class Orientation: NSObject, UIApplicationDelegate {
    static var mask: UIInterfaceOrientationMask = .portrait

    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = Scenes.self
        return configuration
    }

    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        Orientation.mask
    }

    @MainActor static func turn(_ new: UIInterfaceOrientationMask) {
        mask = new
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        var controller = scene.keyWindow?.rootViewController
        while let current = controller {
            current.setNeedsUpdateOfSupportedInterfaceOrientations()
            controller = current.presentedViewController
        }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: new)) { _ in }
    }
}

extension Notification.Name { static let shaken = Notification.Name("shaken") }

/// O iOS avisa a janela quando o iPhone é sacudido; daqui o aviso segue para o app.
extension UIWindow {
    open override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        super.motionEnded(motion, with: event)
        if motion == .motionShake { NotificationCenter.default.post(name: .shaken, object: nil) }
    }
}
