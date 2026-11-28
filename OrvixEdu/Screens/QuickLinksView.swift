import SwiftUI

struct QuickLinksView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var safariURL: URL?

    private var theme: AppTheme {
        AppTheme(isDark: appState.isDarkMode, accent: Color(hex: appState.accentHex))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                theme.background.ignoresSafeArea()
                if appState.config.quickLinks.isEmpty {
                    OrvixEmptyState(
                        systemImage: "link.badge.plus",
                        title: appState.t("ql_empty"),
                        subtitle: appState.t("ql_sub"),
                        theme: theme
                    )
                } else {
                    List(appState.config.quickLinks) { link in
                        Button {
                            if let url = URL(string: link.url) {
                                safariURL = url
                            }
                        } label: {
                            HStack(spacing: 12) {
                                Text(link.icon).font(.title2)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(link.title)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(theme.textPrimary)
                                    if let desc = link.desc, !desc.isEmpty {
                                        Text(desc)
                                            .font(.caption)
                                            .foregroundStyle(theme.textSecondary)
                                    }
                                }
                                Spacer()
                                Image(systemName: "arrow.up.right")
                                    .foregroundStyle(theme.accent)
                            }
                        }
                        .listRowBackground(theme.surface)
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle(appState.t("ql_title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button(appState.t("close")) { dismiss() } }
            }
            .sheet(isPresented: Binding(get: { safariURL != nil }, set: { if !$0 { safariURL = nil } })) {
                if let safariURL { SafariBrowserView(url: safariURL) }
            }
        }
    }
}
