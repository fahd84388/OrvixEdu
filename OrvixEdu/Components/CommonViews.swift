import SwiftUI
import QuickLook
import SafariServices
import UIKit

// MARK: - Splash View
struct SplashView: View {
    @State private var pulse = false

    var body: some View {
        ZStack {
            Color(hex: "#0b1220").ignoresSafeArea()
            Image("SplashBg")
                .resizable()
                .scaledToFill()
                .opacity(0.14)
                .ignoresSafeArea()

            VStack(spacing: 16) {
                Image("HeaderLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 96, height: 96)
                    .scaleEffect(pulse ? 1.04 : 0.96)
                    .animation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true), value: pulse)

                Text("ORVIX EDU")
                    .font(.system(size: 28, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .tracking(1.2)

                Text("You Will Never Walk Alone")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color(hex: "#93c5fd"))

                ProgressView()
                    .tint(Color(hex: "#3b82f6"))
                    .padding(.top, 12)
            }
        }
        .onAppear { pulse = true }
    }
}

// MARK: - Biometric Lock Overlay
struct BiometricLockOverlay: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        ZStack {
            Color(hex: "#0b1220").opacity(0.97).ignoresSafeArea()
            VStack(spacing: 18) {
                Image(systemName: "faceid")
                    .font(.system(size: 56))
                    .foregroundStyle(Color(hex: appState.accentHex))
                Text(appState.t("unlock_title"))
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)
                Button {
                    Task { await appState.unlockWithBiometrics() }
                } label: {
                    Text(appState.t("unlock_btn"))
                        .font(.headline)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 28)
                        .padding(.vertical, 14)
                        .background(Color(hex: appState.accentHex).gradient)
                        .clipShape(Capsule())
                }
            }
            .padding()
        }
    }
}

// MARK: - Force Update Overlay
struct ForceUpdateOverlay: View {
    let info: AppVersionResponse
    @Environment(\.openURL) private var openURL

    var body: some View {
        ZStack {
            Color(hex: "#040810").opacity(0.95).ignoresSafeArea()
            VStack(spacing: 16) {
                Text("🚀").font(.system(size: 52))
                Text("Update Required")
                    .font(.title2.weight(.heavy))
                    .foregroundStyle(.white)
                Text("ORVIX EDU v\(info.versionName ?? "\(info.versionCode ?? 0)") is available. Please update to continue.")
                    .font(.subheadline)
                    .foregroundStyle(Color(hex: "#cbd5e1"))
                    .multilineTextAlignment(.center)
                if let notes = info.releaseNotes, !notes.isEmpty {
                    Text(notes)
                        .font(.caption)
                        .foregroundStyle(Color(hex: "#93c5fd"))
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(hex: "#111a2e"))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                if let urlStr = info.downloadUrl, let url = URL(string: urlStr) {
                    Button {
                        openURL(url)
                    } label: {
                        Text("Update Now")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Color(hex: "#3b82f6").gradient)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
            .padding(24)
            .background(Color(hex: "#0b1220"))
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(Color(hex: "#3b82f6").opacity(0.4)))
            .padding(24)
        }
    }
}

// MARK: - User Avatar View (handles base64 DataURL or default gender icon)
struct UserAvatarView: View {
    let photoDataURL: String
    let gender: String
    var size: CGFloat = 40

    var body: some View {
        Group {
            if let img = decodeBase64Image(photoDataURL) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    Color(hex: "#111a2e")
                    Image(systemName: gender == "female" ? "person.crop.circle.fill" : "person.fill")
                        .font(.system(size: size * 0.46))
                        .foregroundStyle(gender == "female" ? Color(hex: "#f472b6") : (gender == "male" ? Color(hex: "#60a5fa") : Color(hex: "#94a3b8")))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().stroke(Color(hex: "#94a3b8").opacity(0.25), lineWidth: 1))
    }

    private func decodeBase64Image(_ str: String) -> UIImage? {
        guard !str.isEmpty else { return nil }
        let b64: String
        if let comma = str.firstIndex(of: ",") {
            b64 = String(str[str.index(after: comma)...])
        } else {
            b64 = str
        }
        guard let data = Data(base64Encoded: b64) else { return nil }
        return UIImage(data: data)
    }
}

// MARK: - Online Status Pill
struct OnlineStatusPill: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var network: NetworkMonitor

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(network.isConnected ? Color.green : Color.red)
                .frame(width: 7, height: 7)
            Text(network.isConnected ? appState.t("online") : appState.t("offline"))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(network.isConnected ? .green : .red)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background((network.isConnected ? Color.green : Color.red).opacity(0.14))
        .clipShape(Capsule())
    }
}

// MARK: - Empty State View
struct OrvixEmptyState: View {
    let systemImage: String
    let title: String
    let subtitle: String
    let theme: AppTheme

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 38))
                .foregroundStyle(theme.textSecondary.opacity(0.55))
            Text(title)
                .font(.headline)
                .foregroundStyle(theme.textPrimary)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(theme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .padding(.horizontal, 20)
    }
}

// MARK: - UIKit Bridges (Share Sheet, QuickLook, Safari, Camera)
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct QuickLookPreview: UIViewControllerRepresentable {
    let fileURL: URL

    func makeCoordinator() -> Coordinator { Coordinator(fileURL: fileURL) }

    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: QLPreviewController, context: Context) {}

    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        let fileURL: URL
        init(fileURL: URL) { self.fileURL = fileURL }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            fileURL as NSURL
        }
    }
}

struct SafariBrowserView: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }
    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {}
}

struct CameraCaptureView: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let onImageCaptured: (UIImage) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraCaptureView
        init(parent: CameraCaptureView) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage {
                parent.onImageCaptured(image)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
