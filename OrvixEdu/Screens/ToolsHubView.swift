import SwiftUI

struct ToolsHubView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var offlineManager: OfflineStorageManager
    @EnvironmentObject private var router: DeepLinkRouter

    private var theme: AppTheme {
        AppTheme(isDark: appState.isDarkMode, accent: Color(hex: appState.accentHex))
    }

    private var isTeacher: Bool {
        appState.user?.isTeacher == true
    }

    var body: some View {
        NavigationStack {
            ZStack {
                theme.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 16) {
                        profileCard

                        if appState.hasAdminAccess {
                            Button {
                                router.activeHubRoute = .adminPanel
                            } label: {
                                HStack {
                                    Image(systemName: "gearshape.2.fill")
                                        .font(.title2)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(appState.t("menu_admin"))
                                            .font(.headline)
                                        Text(appState.isOwnerUser ? "Owner Access" : "Admin / Instructor Access")
                                            .font(.caption)
                                            .opacity(0.85)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.forward")
                                }
                                .foregroundStyle(.white)
                                .padding(14)
                                .background(theme.accentGradient)
                                .clipShape(RoundedRectangle(cornerRadius: 16))
                            }
                        }

                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                            hubTile(route: .attendance, icon: "checkmark.seal.fill", color: .green, title: appState.t("menu_attendance"))

                            if !isTeacher {
                                hubTile(route: .grades, icon: "chart.bar.fill", color: .blue, title: appState.t("menu_grades"))
                                hubTile(route: .weeklyTasks, icon: "checklist", color: .indigo, title: appState.t("menu_weekly"))
                                hubTile(route: .vote, icon: "chart.pie.fill", color: .purple, title: appState.t("menu_vote"))
                                hubTile(route: .quickLinks, icon: "link", color: .cyan, title: appState.t("menu_quick_links"))
                                hubTile(route: .favorites, icon: "star.fill", color: .yellow, title: appState.t("menu_favorites"))
                                hubTile(route: .todo, icon: "list.bullet.clipboard.fill", color: .orange, title: appState.t("menu_todo"))
                                hubTile(route: .voiceNotes, icon: "mic.fill", color: .red, title: appState.t("menu_voice"))
                                hubTile(route: .calculator, icon: "function", color: .teal, title: appState.t("menu_calc"))
                            }

                            hubTile(route: .offlineDownloads, icon: "arrow.down.circle.fill", color: .mint, title: appState.t("menu_offline"), badge: offlineManager.records.isEmpty ? nil : "\(offlineManager.records.count)")
                            hubTile(route: .settings, icon: "slider.horizontal.3", color: .gray, title: appState.t("menu_settings"))
                        }
                    }
                    .padding(14)
                }
            }
            .navigationTitle(appState.t("tab_hub"))
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $router.activeHubRoute) { route in
                destinationView(for: route)
                    .environmentObject(appState)
                    .environmentObject(offlineManager)
                    .environment(\.layoutDirection, appState.language.layoutDirection)
            }
        }
    }

    private var profileCard: some View {
        HStack(spacing: 12) {
            UserAvatarView(photoDataURL: appState.user?.photo ?? "", gender: appState.user?.gender ?? "", size: 52)
            VStack(alignment: .leading, spacing: 3) {
                Text(appState.user?.name ?? appState.t("guest_name"))
                    .font(.headline)
                    .foregroundStyle(theme.textPrimary)
                Text(appState.user?.email ?? appState.t("guest_sub"))
                    .font(.caption)
                    .foregroundStyle(theme.textSecondary)
                Text(appState.scope.displayBotName)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(theme.accent)
            }
            Spacer()
            Button {
                appState.showScopeSelector = true
            } label: {
                Text("Scope")
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(theme.accent.opacity(0.16))
                    .clipShape(Capsule())
            }
        }
        .padding(14)
        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(theme.border))
        .onTapGesture { appState.showAuthSheet = true }
    }

    private func hubTile(route: HubRoute, icon: String, color: Color, title: String, badge: String? = nil) -> some View {
        Button {
            HapticService.impact(.light)
            router.activeHubRoute = route
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: icon)
                        .font(.title2)
                        .foregroundStyle(color)
                    Spacer()
                    if let badge {
                        Text(badge)
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(color.opacity(0.2))
                            .foregroundStyle(color)
                            .clipShape(Capsule())
                    }
                }
                Text(title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
            .background(theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(theme.border))
        }
    }

    @ViewBuilder
    private func destinationView(for route: HubRoute) -> some View {
        switch route {
        case .grades: GradeTrackerView()
        case .attendance: AttendanceView()
        case .weeklyTasks: WeeklyTasksView()
        case .vote: VotePollView()
        case .quickLinks: QuickLinksView()
        case .todo: TodoListView()
        case .voiceNotes: VoiceNotesView()
        case .calculator: CalculatorView()
        case .offlineDownloads: OfflineDownloadsView()
        case .favorites: FavoritesView()
        case .settings: SettingsView()
        case .adminPanel: AdminPanelView()
        }
    }
}
