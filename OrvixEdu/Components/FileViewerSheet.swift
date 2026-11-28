import SwiftUI
import UIKit
import PDFKit
import AVKit
import AVFoundation

enum ViewerMediaKind {
    case pdf, image, video, audio, office, other

    static func detect(fileName: String, url: String, type: String) -> ViewerMediaKind {
        let n = fileName.lowercased()
        let u = url.lowercased()
        if n.hasSuffix(".pdf") || u.contains("/document/") || u.contains("/presentation/") || type == "pdf" { return .pdf }
        if [".mp4", ".webm", ".mkv", ".mov", ".avi", ".m4v"].contains(where: { n.hasSuffix($0) }) || type == "video" { return .video }
        if [".mp3", ".wav", ".m4a", ".ogg", ".aac"].contains(where: { n.hasSuffix($0) }) || type == "audio" { return .audio }
        if [".jpg", ".jpeg", ".png", ".webp", ".gif", ".bmp"].contains(where: { n.hasSuffix($0) }) || type == "image" { return .image }
        if [".doc", ".docx", ".ppt", ".pptx", ".xls", ".xlsx", ".csv", ".txt"].contains(where: { n.hasSuffix($0) }) { return .office }
        return .other
    }
}

struct FileViewerSheet: View {
    let item: CourseItem
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var offlineManager: OfflineStorageManager
    @Environment(\.dismiss) private var dismiss

    @State private var localURL: URL?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var showShare = false
    @State private var showSafari = false

    private var theme: AppTheme {
        AppTheme(isDark: appState.isDarkMode, accent: Color(hex: appState.accentHex))
    }

    private var kind: ViewerMediaKind {
        ViewerMediaKind.detect(fileName: item.name, url: item.link ?? "", type: item.type)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                theme.background.ignoresSafeArea()

                if isLoading {
                    VStack(spacing: 12) {
                        ProgressView()
                            .scaleEffect(1.2)
                        Text(appState.language == .arabic ? "جاري تجهيز الملف..." : "Preparing file...")
                            .font(.subheadline)
                            .foregroundStyle(theme.textSecondary)
                    }
                } else if let errorMessage {
                    VStack(spacing: 14) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 40))
                            .foregroundStyle(.orange)
                        Text(errorMessage)
                            .font(.subheadline)
                            .foregroundStyle(theme.textPrimary)
                            .multilineTextAlignment(.center)
                        if let link = item.link, URL(string: link) != nil {
                            Button("Open in Browser") {
                                showSafari = true
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        Button(appState.t("retry")) {
                            Task { await loadContent() }
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding()
                } else if let localURL {
                    mediaBody(for: localURL)
                } else if let link = item.link, let remoteURL = offlineManager.directDownloadURL(for: link) {
                    if kind == .video {
                        VideoPlayer(player: AVPlayer(url: remoteURL))
                            .ignoresSafeArea(edges: .bottom)
                    } else {
                        QuickLookPreview(fileURL: remoteURL)
                    }
                }
            }
            .navigationTitle(item.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(appState.t("close")) { dismiss() }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if localURL != nil {
                        Button {
                            showShare = true
                        } label: {
                            Image(systemName: "square.and.arrow.up")
                        }
                        if offlineManager.isCached(url: item.link, name: item.name) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                        }
                    }
                }
            }
            .sheet(isPresented: $showShare) {
                if let localURL {
                    ShareSheet(items: [localURL])
                }
            }
            .sheet(isPresented: $showSafari) {
                if let link = item.link, let u = URL(string: link) {
                    SafariBrowserView(url: u)
                }
            }
            .task {
                await loadContent()
            }
        }
    }

    @ViewBuilder
    private func mediaBody(for url: URL) -> some View {
        switch kind {
        case .pdf:
            PDFKitRepresentedView(url: url)
                .ignoresSafeArea(edges: .bottom)
        case .image:
            ZoomableLocalImageView(url: url)
        case .video:
            VideoPlayer(player: AVPlayer(url: url))
                .ignoresSafeArea(edges: .bottom)
        case .audio:
            NativeAudioPlayerView(url: url, title: item.name, theme: theme)
        case .office, .other:
            QuickLookPreview(fileURL: url)
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private func loadContent() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        if let existing = offlineManager.localRecord(forURL: item.link, name: item.name) {
            localURL = offlineManager.localFileURL(for: existing)
            return
        }

        guard let link = item.link, !link.isEmpty, link != "#" else {
            errorMessage = "File link is unavailable."
            return
        }

        if kind == .video, let remote = offlineManager.directDownloadURL(for: link) {
            localURL = remote
            // Also cache in background if video caching is enabled
            if appState.offlineSettings.downloadVideos {
                Task {
                    _ = try? await offlineManager.downloadFile(urlString: link, fileName: item.name, type: item.type)
                }
            }
            return
        }

        do {
            let record = try await offlineManager.downloadFile(urlString: link, fileName: item.name, type: item.type)
            localURL = offlineManager.localFileURL(for: record)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - PDFKit View
struct PDFKitRepresentedView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PDFView {
        let pdfView = PDFView()
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.displayDirection = .vertical
        pdfView.backgroundColor = UIColor(red: 11/255, green: 18/255, blue: 32/255, alpha: 1)
        pdfView.document = PDFDocument(url: url)
        return pdfView
    }

    func updateUIView(_ uiView: PDFView, context: Context) {
        if uiView.document?.documentURL != url {
            uiView.document = PDFDocument(url: url)
        }
    }
}

// MARK: - Zoomable Image Viewer
struct ZoomableLocalImageView: View {
    let url: URL
    @State private var scale: CGFloat = 1.0

    var body: some View {
        ScrollView([.horizontal, .vertical]) {
            if let data = try? Data(contentsOf: url), let img = UIImage(data: data) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(scale)
                    .frame(minWidth: UIScreen.main.bounds.width, minHeight: UIScreen.main.bounds.height * 0.75)
                    .gesture(
                        MagnificationGesture()
                            .onChanged { val in scale = max(1.0, min(val, 4.0)) }
                    )
                    .onTapGesture(count: 2) {
                        withAnimation { scale = scale > 1.2 ? 1.0 : 2.2 }
                    }
            } else {
                Text("Unable to decode image.")
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Native Audio Player
struct NativeAudioPlayerView: View {
    let url: URL
    let title: String
    let theme: AppTheme

    @State private var player: AVAudioPlayer?
    @State private var isPlaying = false
    @State private var progress: Double = 0
    @State private var duration: Double = 1
    @State private var timer: Timer?

    var body: some View {
        VStack(spacing: 24) {
            ZStack {
                Circle()
                    .fill(theme.accent.opacity(0.16))
                    .frame(width: 140, height: 140)
                Image(systemName: "waveform")
                    .font(.system(size: 54))
                    .foregroundStyle(theme.accent)
            }

            Text(title)
                .font(.headline)
                .foregroundStyle(theme.textPrimary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            VStack(spacing: 6) {
                Slider(value: $progress, in: 0...max(duration, 1)) { editing in
                    if !editing {
                        player?.currentTime = progress
                    }
                }
                HStack {
                    Text(formatTime(progress))
                    Spacer()
                    Text(formatTime(duration))
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(theme.textSecondary)
            }
            .padding(.horizontal, 28)

            Button {
                togglePlayback()
            } label: {
                Image(systemName: isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 68))
                    .foregroundStyle(theme.accent)
            }
        }
        .onAppear {
            if let p = try? AVAudioPlayer(contentsOf: url) {
                player = p
                duration = p.duration
                p.prepareToPlay()
            }
        }
        .onDisappear {
            timer?.invalidate()
            player?.stop()
        }
    }

    private func togglePlayback() {
        guard let player else { return }
        if player.isPlaying {
            player.pause()
            isPlaying = false
            timer?.invalidate()
        } else {
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try? AVAudioSession.sharedInstance().setActive(true)
            player.play()
            isPlaying = true
            timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { _ in
                progress = player.currentTime
                if !player.isPlaying {
                    isPlaying = false
                    timer?.invalidate()
                }
            }
        }
    }

    private func formatTime(_ secs: Double) -> String {
        let s = Int(secs)
        return String(format: "%02d:%02d", s / 60, s % 60)
    }
}
