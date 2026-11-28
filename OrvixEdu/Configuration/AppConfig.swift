import Foundation

/// Central runtime configuration matching the ORVIX EDU web backend.
/// No secret API keys are embedded in the iOS binary; AI, OTP, uploads,
/// and admin mutations flow through the authenticated Cloudflare Worker.
enum AppConfig {
    static let appName = "ORVIX EDU"
    static let shortName = "UniBot"
    static let appVersion = "1.0.1"
    static let versionCode = 2

    static let workerBaseURL = URL(string: "https://orvix-unibot-api.love0live0life0alone.workers.dev")!
    static let firebaseRootURL = URL(string: "https://libirary-b2424-default-rtdb.firebaseio.com")!
    static let defaultBackgroundURL = URL(string: "https://raw.githubusercontent.com/peacemaker3050-ux/2ndMec/main/110.jpeg")!
    static let whatsAppAdminBotURL = URL(string: "https://wa.me/15551837071")!

    static let ownerEmails: Set<String> = [
        "peacemaker3050@gmail.com",
        "hamdy447702@feng.bu.edu.eg"
    ]

    static let universityEmailDomain = "@feng.bu.edu.eg"
    static let syncIntervalSeconds: TimeInterval = 4.0
    static let chatPollIntervalSeconds: TimeInterval = 5.0
    static let scheduleSyncIntervalSeconds: TimeInterval = 8.0

    static let accentPaletteHex: [String] = [
        "#3b82f6", // Blue
        "#6366f1", // Indigo
        "#10b981", // Emerald
        "#f43f5e", // Rose
        "#f59e0b", // Amber
        "#8b5cf6", // Violet
        "#06b6d4"  // Cyan
    ]
}
