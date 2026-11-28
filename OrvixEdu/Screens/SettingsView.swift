import SwiftUI
import PhotosUI
import UIKit

struct SettingsView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var offlineManager: OfflineStorageManager
    @Environment(\.dismiss) private var dismiss

    @State private var selectedPhoto: PhotosPickerItem?
    @State private var offlineSettings: OfflineSettings = OfflineSettings()

    var body: some View {
        NavigationStack {
            Form {
                if let user = appState.user, user.verified {
                    Section("Profile") {
                        HStack(spacing: 12) {
                            UserAvatarView(photoDataURL: user.photo, gender: user.gender, size: 52)
                            VStack(alignment: .leading) {
                                Text(user.name).font(.headline)
                                Text(user.email).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        PhotosPicker(selection: $selectedPhoto, matching: .images) {
                            Label(user.photo.isEmpty ? "Add Photo" : "Change Photo", systemImage: "photo")
                        }
                    }
                }

                Section("Appearance & Language") {
                    Picker(appState.t("menu_language"), selection: Binding(
                        get: { appState.language },
                        set: { appState.setLanguage($0) }
                    )) {
                        ForEach(AppLanguage.allCases) { lang in
                            Text(lang.displayName).tag(lang)
                        }
                    }

                    Toggle(appState.t("menu_dark_mode"), isOn: Binding(
                        get: { appState.isDarkMode },
                        set: { appState.setDarkMode($0) }
                    ))

                    HStack {
                        Text("Accent Color")
                        Spacer()
                        HStack(spacing: 8) {
                            ForEach(AppConfig.accentPaletteHex, id: \.self) { hex in
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: 24, height: 24)
                                    .overlay(
                                        Circle().stroke(Color.white, lineWidth: appState.accentHex == hex ? 2.5 : 0)
                                    )
                                    .onTapGesture {
                                        appState.setAccentHex(hex)
                                    }
                            }
                        }
                    }
                }

                Section("Security") {
                    Toggle(appState.t("face_id_lock"), isOn: Binding(
                        get: { appState.biometricLockEnabled },
                        set: { appState.setBiometricLock($0) }
                    ))
                }

                Section("Offline Sync & Caching") {
                    Toggle("Auto-download new files", isOn: $offlineSettings.autoDownload)
                    Toggle("Download over Wi-Fi only", isOn: $offlineSettings.wifiOnly)
                    Toggle("Books & PDFs", isOn: $offlineSettings.downloadPdf)
                    Toggle("Images & Sheets", isOn: $offlineSettings.downloadImages)
                    Toggle("Audio Recordings", isOn: $offlineSettings.downloadAudios)
                    Toggle("Videos", isOn: $offlineSettings.downloadVideos)

                    HStack {
                        Text("Cached Storage")
                        Spacer()
                        Text("\(offlineManager.records.count) files • \(offlineManager.formattedTotalSizeMB)")
                            .foregroundStyle(.secondary)
                    }
                }

                Section {
                    Button(appState.t("settings_save")) {
                        appState.saveOfflineSettings(offlineSettings)
                        HapticService.notify(.success)
                        dismiss()
                    }
                    .fontWeight(.bold)

                    if appState.isAuthenticated {
                        Button(appState.t("menu_signout"), role: .destructive) {
                            dismiss()
                            appState.signOut()
                        }
                    }
                }

                Section {
                    HStack {
                        Spacer()
                        Text("ORVIX EDU v\(AppConfig.appVersion)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                }
            }
            .navigationTitle(appState.t("settings_title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button(appState.t("close")) { dismiss() } }
            }
            .onAppear {
                offlineSettings = appState.offlineSettings
            }
            .onChange(of: selectedPhoto) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let img = UIImage(data: data) {
                        let authVM = AuthViewModel()
                        authVM.setPickedImage(img)
                        let b64 = authVM.photoBase64DataURL
                        if var u = appState.user {
                            u.photo = b64
                            appState.saveAuthenticatedUser(u, password: nil)
                            try? await WorkerAPIService.shared.updateProfile(
                                email: u.email,
                                password: appState.currentPassword,
                                updates: ["photo": b64]
                            )
                        }
                    }
                }
            }
        }
    }
}
