import SwiftUI

struct OfflineDownloadsView: View {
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
                VStack(spacing: 12) {
                    HStack {
                        Text("\(offlineManager.records.count) files • \(offlineManager.formattedTotalSizeMB)")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.green)
                        Spacer()
                        if !offlineManager.records.isEmpty {
                            Button("Clear All", role: .destructive) {
                                offlineManager.clearAll()
                            }
                            .font(.caption.weight(.bold))
                        }
                    }
                    .padding(12)
                    .background(theme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .padding(.horizontal, 14)

                    if offlineManager.records.isEmpty {
                        OrvixEmptyState(
                            systemImage: "arrow.down.circle",
                            title: "No Offline Files",
                            subtitle: "Open any lecture file to cache it for offline reading.",
                            theme: theme
                        )
                        Spacer()
                    } else {
                        List {
                            ForEach(offlineManager.records) { rec in
                                Button {
                                    viewerItem = CourseItem(id: rec.id, name: rec.name, type: rec.type, link: rec.url)
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(rec.name)
                                                .font(.subheadline.weight(.bold))
                                                .foregroundStyle(theme.textPrimary)
                                            Text("\(String(format: "%.1f", Double(rec.sizeBytes) / 1024.0)) KB • Available Offline")
                                                .font(.caption2)
                                                .foregroundStyle(.green)
                                        }
                                        Spacer()
                                    }
                                }
                                .listRowBackground(theme.surface)
                            }
                            .onDelete { offsets in
                                for idx in offsets {
                                    offlineManager.deleteRecord(offlineManager.records[idx])
                                }
                            }
                        }
                        .scrollContentBackground(.hidden)
                    }
                }
                .padding(.top, 8)
            }
            .navigationTitle(appState.t("menu_offline"))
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
