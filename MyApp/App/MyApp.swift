import SwiftUI
import KVRouterKit
import KVToastKit
import KVLoggingKit
import KVLoggingSwiftUI
import KVDIKit
import KVNetworkit

@main
struct MyApp: App {

    @StateObject private var router: KVAppRouter
    @StateObject private var language: LanguageStore
    @State private var session: SessionController

    private let toastCenter: KVToastCenter
    private let logger: LogClient

    // The composition root. Everything the app is wired from happens here, once,
    // in an order that matters:
    init() {
        // A hosted test bundle launches the app first, so this runs before every
        // test run. Tests build their own dependencies explicitly and need none
        // of the below — booting it would make them slower and dependent on the
        // keychain and the network stack.
        if AppEnvironment.isRunningTests {
            let logger = LogClient.disabled
            let toastCenter = KVToastCenter()
            let router = KVAppRouter()
            let session = SessionController(logger: logger)
            session.router = router
            self.logger = logger
            self.toastCenter = toastCenter
            _router = StateObject(wrappedValue: router)
            _language = StateObject(wrappedValue: LanguageStore(defaults: .previewDefaults))
            _session = State(wrappedValue: session)
            return
        }

        // 1. Logging first, so anything that fails after this point is recorded.
        let logger = AppBootstrap.startLogging()

        // 2. Token của lần cài trước không được sống sang lần cài này. Phải chạy
        //    TRƯỚC SessionController — nó seed `isSignedIn` từ chính keychain đó.
        AppBootstrap.clearTokensOnFirstLaunch(logger: logger)

        // 3. The main-actor objects the app owns for its whole life.
        let toastCenter = KVToastCenter()
        let language = LanguageStore()
        let session = SessionController(logger: logger)
        let router = KVAppRouter(middlewares: [
            AuthGuardMiddleware(
                isSignedIn: { session.isSignedIn },
                signInRoute: AuthRoute.signIn
            ),
            NavigationLogMiddleware(logger: logger)
        ])
        session.router = router

        // 4. Fill the app layer of the dependency graph. Keys whose live value
        //    needs one of the objects above cannot resolve before this runs —
        //    everything else already resolves on read, so order is not a trap.
        KVDependencies.prepare {
            $0.logger = logger
            // Auth is declared here, not baked into `APIClientFactory`: this is
            // the line an app without login simply does not have, and the
            // factory stays one file for every app. The client itself resolves
            // on first read and picks these up then.
            $0.authInterceptors = [
                KVAuthInterceptor(
                    tokenProvider: { KeychainTokenStore.shared.accessToken }
                ),
                TokenRefreshInterceptor(
                    tokenStore: KeychainTokenStore.shared,
                    environment: .current
                )
            ]
            $0.toast = .live(toastCenter, language: language)
            $0.router = router
        }

        self.logger = logger
        self.toastCenter = toastCenter
        _router = StateObject(wrappedValue: router)
        _language = StateObject(wrappedValue: language)
        _session = State(wrappedValue: session)

        logger.info("Application launched", category: "lifecycle")
    }

    var body: some Scene {
        WindowGroup {
            // NAV-03: back swipe phải chạy ở mọi màn. iOS 26+ vuốt từ bất kỳ đâu trên màn
            // (màn `.system` do UIKit lo; màn transition riêng nhờ vùng bắt rộng cả màn).
            KVRouterHost(
                router: router,
                defaultTransition: .system,
                interactivePopEdgeWidth: AppNavigation.popEdgeWidth
            ) {
                RootView(session: session)
            }
            .appRoutes()
            // IPAD-01: đo cửa sổ một lần, mọi màn (kể cả màn push, sheet) đọc `\.appLayout`.
            // Đặt quanh host chứ không trong RootView: màn push nhận environment từ stack.
            .appLayoutRoot()
            // Deep links are parsed by the app and pushed as ordinary typed
            // routes, so a linked screen is indistinguishable from a tapped one
            // — same registry, same middleware, same restoration.
            .onOpenURL { url in
                guard let route = AppDeepLink.route(for: url) else { return }
                router.setPath(AppDeepLink.stack(for: route))
            }
            .kvToast(style: AppToast.style, center: toastCenter)
            .kvLogging(logger)
            // Ngôn ngữ chọn trong app đi vào đây, và SwiftUI resolve lại mọi
            // `Text` mang key. Không ghi `AppleLanguages` + bắt khởi động lại.
            .environment(\.locale, language.locale)
            .environmentObject(language)
            // `.id` để đổi ngôn ngữ là **rebuild cả cây**. Không có nó thì `Text`
            // đổi ngay nhưng `navigationTitle` thì không: title do navigation bar
            // của UIKit vẽ và nó không resolve lại khi environment đổi — đã thấy
            // tận mắt, tiêu đề giữ nguyên tiếng Việt tới khi mở lại màn.
            // Stack không mất: `KVAppRouter` giữ path bên ngoài view identity.
            .id(language.current)
            .task { await session.observeSessionChanges() }
        }
    }
}
