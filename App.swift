import SwiftUI
import AuthenticationServices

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
    @State private var showPlayer = false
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
            TabView {
                Tab("Início", systemImage: "house.fill") { Home() }
                Tab("Podcasts", systemImage: "mic.fill") { Podcasts() }
                Tab("Biblioteca", systemImage: "music.note.square.stack.fill") { Library() }
                Tab("Buscar", systemImage: "magnifyingglass") { Search() }
            }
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
}

/// O app fica em pé, a não ser enquanto uma tela deitada está aberta.
final class Orientation: NSObject, UIApplicationDelegate {
    static var mask: UIInterfaceOrientationMask = .portrait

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
