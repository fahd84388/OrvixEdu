import SwiftUI

struct NewFilesSheet: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var homeVM: HomeViewModel
    @Environment(\.dismiss) private var dismiss

    let onSelectFile: (CourseItem) -> Void

    private var theme: AppTheme {
        AppTheme(isDark: appState.isDarkMode, accent: Color(hex: appState.accentHex))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                theme.background.ignoresSafeArea()
                VStack(spacing: 12) {
                    Toggle(isOn: Binding(
                        get: { appState.newFilesAlertsEnabled },
                        set: { appState.toggleNewFilesAlerts($0) }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(appState.language == .arabic ? "إشعارات الملفات الجديدة" : "New Files Alerts")
                                .font(.subheadline.weight(.bold))
                            Text(appState.language == .arabic ? "تنبيه عند رفع ملف خلال 24 ساعة" : "Notify when new files are uploaded")
                                .font(.caption)
                                .foregroundStyle(theme.textSecondary)
                        }
                    }
                    .padding()
                    .background(theme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(theme.border))
                    .padding(.horizontal)

                    let recent = homeVM.recentFiles24h(from: appState.config.database)
                    if recent.isEmpty {
                        OrvixEmptyState(
                            systemImage: "tray",
                            title: appState.language == .arabic ? "لا توجد ملفات جديدة" : "No New Files (24h)",
                            subtitle: appState.language == .arabic ? "لم يتم رفع ملفات خلال آخر 24 ساعة." : "No materials uploaded in the past 24 hours.",
                            theme: theme
                        )
                    } else {
                        List(recent) { entry in
                            Button {
                                dismiss()
                                onSelectFile(CourseItem(
                                    id: entry.id,
                                    name: entry.name,
                                    type: entry.type,
                                    link: entry.link,
                                    ts: entry.ts
                                ))
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(entry.name)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(theme.textPrimary)
                                    Text(entry.path.joined(separator: " › "))
                                        .font(.caption)
                                        .foregroundStyle(theme.textSecondary)
                                }
                            }
                            .listRowBackground(theme.surface)
                        }
                        .scrollContentBackground(.hidden)
                    }
                }
                .padding(.top, 8)
            }
            .navigationTitle(appState.t("home_new_files_24h"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(appState.t("close")) { dismiss() }
                }
            }
        }
    }
}
