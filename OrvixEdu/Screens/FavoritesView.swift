import SwiftUI

struct FavoritesView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var offlineManager: OfflineStorageManager
    @Environment(\.dismiss) private var dismiss
    @State private var viewerItem: CourseItem?

    private var theme: AppTheme {
        AppTheme(isDark: appState.isDarkMode, accent: Color(hex: appState.accentHex))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                theme.background.ignoresSafeArea()
                if appState.favorites.isEmpty {
                    OrvixEmptyState(
                        systemImage: "star.slash",
                        title: appState.t("fav_empty"),
                        subtitle: "",
                        theme: theme
                    )
                } else {
                    List {
                        ForEach(appState.favorites) { fav in
                            Button {
                                viewerItem = CourseItem(id: fav.id, name: fav.name, type: "file", link: fav.link)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "doc.fill").foregroundStyle(theme.accent)
                                    Text(fav.name)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(theme.textPrimary)
                                    Spacer()
                                }
                            }
                            .listRowBackground(theme.surface)
                        }
                        .onDelete { offsets in
                            for idx in offsets {
                                appState.removeFavorite(id: appState.favorites[idx].id)
                            }
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle(appState.t("fav_title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button(appState.t("close")) { dismiss() } }
            }
            .sheet(item: $viewerItem) { item in
                FileViewerSheet(item: item)
                    .environmentObject(appState)
                    .environmentObject(offlineManager)
            }
        }
    }
}
