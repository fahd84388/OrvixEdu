import SwiftUI

struct MainTabView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var router: DeepLinkRouter

    var body: some View {
        TabView(selection: $router.selectedTab) {
            HomeView()
                .tabItem {
                    Label(appState.t("tab_home"), systemImage: "house.fill")
                }
                .tag(AppTab.home)

            ScheduleView()
                .tabItem {
                    Label(appState.t("tab_schedule"), systemImage: "calendar")
                }
                .tag(AppTab.schedule)

            ShoubraAIView()
                .tabItem {
                    Label(appState.t("tab_ai"), systemImage: "sparkles")
                }
                .tag(AppTab.shoubraAI)

            CommunityChatView()
                .tabItem {
                    Label(appState.t("tab_chat"), systemImage: "bubble.left.and.bubble.right.fill")
                }
                .tag(AppTab.community)

            ToolsHubView()
                .tabItem {
                    Label(appState.t("tab_hub"), systemImage: "square.grid.2x2.fill")
                }
                .tag(AppTab.hub)
        }
        .onChange(of: router.selectedTab) { _, _ in
            HapticService.selection()
        }
    }
}
