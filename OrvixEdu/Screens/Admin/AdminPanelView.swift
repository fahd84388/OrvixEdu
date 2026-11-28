import SwiftUI

struct AdminPanelView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @StateObject private var vm = AdminViewModel()

    private var theme: AppTheme {
        AppTheme(isDark: appState.isDarkMode, accent: Color(hex: appState.accentHex))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                theme.background.ignoresSafeArea()
                VStack(spacing: 0) {
                    tabBar

                    if !vm.statusMessage.isEmpty {
                        Text(vm.statusMessage)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(theme.accent)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                    }

                    Divider()

                    Group {
                        switch vm.selectedTab {
                        case .settings: AdminSettingsTabView(vm: vm)
                        case .notifications: AdminNotificationsTabView(vm: vm)
                        case .broadcast: AdminBroadcastTabView(vm: vm)
                        case .data: AdminDataTabView(vm: vm)
                        case .appSettings: AdminAppSettingsTabView(vm: vm)
                        case .grades: AdminGradesTabView(vm: vm)
                        case .vote: AdminVoteTabView(vm: vm)
                        case .links: AdminLinksTabView(vm: vm)
                        case .ops: AdminOpsTabView(vm: vm)
                        case .chatMembers: AdminChatMembersTabView(vm: vm)
                        case .admins: AdminAdminsTabView(vm: vm)
                        case .audit: AdminAuditTabView(vm: vm)
                        case .users: AdminUsersTabView(vm: vm)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .navigationTitle(appState.t("admin_title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(appState.t("close")) { dismiss() }
                }
            }
            .task {
                await vm.initialize(appState: appState)
            }
        }
    }

    private var tabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(vm.visibleTabs(appState: appState)) { tab in
                    let active = vm.selectedTab == tab
                    Button {
                        vm.selectedTab = tab
                        HapticService.selection()
                    } label: {
                        Text(tab.title)
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(active ? theme.accent : theme.surface)
                            .foregroundStyle(active ? .white : theme.textPrimary)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(active ? theme.accent : theme.border))
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .background(theme.surface)
    }
}
