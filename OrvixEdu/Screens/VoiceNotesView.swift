import SwiftUI
import UIKit

struct VoiceNotesView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @StateObject private var vm = VoiceNotesViewModel()
    @State private var shareURL: URL?

    private var theme: AppTheme {
        AppTheme(isDark: appState.isDarkMode, accent: Color(hex: appState.accentHex))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                theme.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 14) {
                        recorderCard

                        if let err = vm.errorMessage {
                            Text(err).font(.caption).foregroundStyle(.red)
                        }

                        if vm.recordings.isEmpty {
                            OrvixEmptyState(
                                systemImage: "mic.slash",
                                title: appState.language == .arabic ? "لا توجد تسجيلات بعد" : "No recordings yet",
                                subtitle: "",
                                theme: theme
                            )
                        } else {
                            ForEach(vm.recordings) { rec in
                                recordingCard(rec)
                            }
                        }
                    }
                    .padding(14)
                }
            }
            .navigationTitle(appState.t("vn_title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button(appState.t("close")) { dismiss() } }
            }
            .sheet(isPresented: Binding(get: { shareURL != nil }, set: { if !$0 { shareURL = nil } })) {
                if let shareURL { ShareSheet(items: [shareURL]) }
            }
            .onAppear { vm.configure(scopeKey: appState.scope.scopeKey) }
        }
    }

    private var recorderCard: some View {
        VStack(spacing: 12) {
            TextField("Recording title (e.g. Thermodynamics Lec 1)", text: $vm.titleInput)
                .inputStyle(theme: theme)

            Text(String(format: "%02d:%02d", vm.elapsedSeconds / 60, vm.elapsedSeconds % 60))
                .font(.system(size: 32, weight: .black, design: .monospaced))
                .foregroundStyle(vm.isRecording ? .red : theme.textPrimary)

            Button {
                Task { await vm.toggleRecording() }
            } label: {
                Label(
                    vm.isRecording ? (appState.language == .arabic ? "إيقاف التسجيل" : "Stop Recording") : (appState.language == .arabic ? "بدء التسجيل" : "Start Recording"),
                    systemImage: vm.isRecording ? "stop.circle.fill" : "record.circle"
                )
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background((vm.isRecording ? Color.red : theme.accent).gradient)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            if vm.hasUnsavedRecording {
                Button {
                    vm.saveCurrentRecording()
                } label: {
                    Text(appState.language == .arabic ? "حفظ التسجيل" : "Save Recording")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color.green.gradient)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
        }
        .padding(14)
        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(theme.border))
    }

    private func recordingCard(_ rec: VoiceNoteRecord) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button {
                    vm.togglePlay(rec)
                } label: {
                    Image(systemName: vm.playingId == rec.id ? "pause.circle.fill" : "play.circle.fill")
                        .font(.title)
                        .foregroundStyle(theme.accent)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(rec.name).font(.subheadline.weight(.bold)).foregroundStyle(theme.textPrimary)
                    Text("\(rec.date) · \(rec.durationSeconds / 60):\(String(format: "%02d", rec.durationSeconds % 60))")
                        .font(.caption2)
                        .foregroundStyle(theme.textSecondary)
                }
                Spacer()
                Button {
                    shareURL = vm.audioFileURL(for: rec)
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                Button(role: .destructive) {
                    vm.delete(rec)
                } label: {
                    Image(systemName: "trash")
                }
            }

            HStack(spacing: 8) {
                Button {
                    Task { await vm.transcribe(rec) }
                } label: {
                    HStack {
                        if vm.busyRecordId == rec.id { ProgressView().scaleEffect(0.7) }
                        Text("Transcribe Audio")
                    }
                    .font(.caption.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(theme.surfaceElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }

                Button {
                    Task { await vm.summarize(rec) }
                } label: {
                    Text("AI Summary")
                        .font(.caption.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(theme.surfaceElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }

            if let transcript = rec.transcript, !transcript.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Transcript").font(.caption.weight(.bold)).foregroundStyle(theme.accent)
                        Spacer()
                        Button("Copy") { UIPasteboard.general.string = transcript }.font(.caption2)
                    }
                    Text(transcript).font(.caption).foregroundStyle(theme.textPrimary).textSelection(.enabled)
                }
                .padding(10)
                .background(theme.surfaceElevated)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            if let summary = rec.summary, !summary.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("AI Summary").font(.caption.weight(.bold)).foregroundStyle(.green)
                        Spacer()
                        Button("Copy") { UIPasteboard.general.string = summary }.font(.caption2)
                    }
                    Text(summary).font(.caption).foregroundStyle(theme.textPrimary).textSelection(.enabled)
                }
                .padding(10)
                .background(theme.surfaceElevated)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }
        .padding(12)
        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(theme.border))
    }
}
