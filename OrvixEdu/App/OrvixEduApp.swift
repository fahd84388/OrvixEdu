import SwiftUI

@main
struct OrvixEduApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var appState = AppState.shared
    @StateObject private var network = NetworkMonitor.shared
    @StateObject private var offlineManager = OfflineStorageManager.shared
    @StateObject private var router = DeepLinkRouter.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootContainerView()
                .environmentObject(appState)
                .environmentObject(network)
                .environmentObject(offlineManager)
                .environmentObject(router)
                .environment(\.layoutDirection, appState.language.layoutDirection)
                .environment(\.locale, appState.language.locale)
                .preferredColorScheme(appState.isDarkMode ? .dark : .light)
                .tint(Color(hex: appState.accentHex))
                .task {
                    await appState.bootstrap()
                }
                .onOpenURL { url in
                    router.handle(url: url)
                }
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active {
                        Task {
                            await appState.checkAppVersion()
                            if appState.isAuthenticated {
                                await appState.fetchConfigNow()
                            }
                        }
                    }
                }
        }
    }
}

struct RootContainerView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        ZStack {
            MainTabView()

            if appState.showSplash {
                SplashView()
                    .transition(.opacity)
                    .zIndex(100)
            }

            if appState.isAppLocked {
                BiometricLockOverlay()
                    .transition(.opacity)
                    .zIndex(110)
            }

            if let update = appState.forceUpdateInfo {
                ForceUpdateOverlay(info: update)
                    .zIndex(120)
            }
        }
        .fullScreenCover(isPresented: $appState.showAuthSheet) {
            AuthOnboardingView(canDismiss: appState.isAuthenticated)
                .environmentObject(appState)
                .environment(\.layoutDirection, appState.language.layoutDirection)
        }
        .sheet(isPresented: $appState.showScopeSelector) {
            ScopeSelectorSheet()
                .environmentObject(appState)
                .environment(\.layoutDirection, appState.language.layoutDirection)
        }
    }
}
