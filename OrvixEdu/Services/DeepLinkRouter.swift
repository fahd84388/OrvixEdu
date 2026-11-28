import Foundation
import Combine

enum AppTab: Int, Hashable {
    case home = 0
    case schedule = 1
    case shoubraAI = 2
    case community = 3
    case hub = 4
}

enum HubRoute: String, Hashable, Identifiable {
    case grades
    case attendance
    case weeklyTasks
    case vote
    case quickLinks
    case todo
    case voiceNotes
    case calculator
    case offlineDownloads
    case favorites
    case settings
    case adminPanel

    var id: String { rawValue }
}

@MainActor
final class DeepLinkRouter: ObservableObject {
    static let shared = DeepLinkRouter()

    @Published var selectedTab: AppTab = .home
    @Published var activeHubRoute: HubRoute?
    @Published var pendingSubject: String?
    @Published var pendingDoctor: String?
    @Published var pendingSection: String?
    @Published var showNewFilesSheet: Bool = false

    private init() {}

    /// Supports URLs like:
    /// - `orvixedu://home`
    /// - `orvixedu://schedule`
    /// - `orvixedu://ai`
    /// - `orvixedu://chat`
    /// - `orvixedu://grades`
    /// - `orvixedu://poll`
    /// - `orvixedu://subject?name=Thermodynamics&doctor=Dr.+Ali`
    func handle(url: URL) {
        guard url.scheme?.lowercased() == "orvixedu" else { return }
        let host = (url.host ?? "").lowercased()
        let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let query = Dictionary(uniqueKeysWithValues: (comps?.queryItems ?? []).compactMap { item in
            item.value.map { (item.name.lowercased(), $0) }
        })

        switch host {
        case "schedule":
            selectedTab = .schedule
        case "ai", "shoubra-ai":
            selectedTab = .shoubraAI
        case "chat", "community":
            selectedTab = .community
        case "grades":
            selectedTab = .hub
            activeHubRoute = .grades
        case "attendance":
            selectedTab = .hub
            activeHubRoute = .attendance
        case "poll", "vote":
            selectedTab = .hub
            activeHubRoute = .vote
        case "weekly", "tasks":
            selectedTab = .hub
            activeHubRoute = .weeklyTasks
        case "voicenotes", "voice":
            selectedTab = .hub
            activeHubRoute = .voiceNotes
        case "calculator", "calc":
            selectedTab = .hub
            activeHubRoute = .calculator
        case "newfiles":
            selectedTab = .home
            showNewFilesSheet = true
        case "subject":
            selectedTab = .home
            pendingSubject = query["name"]
            pendingDoctor = query["doctor"]
            pendingSection = query["section"]
        default:
            selectedTab = .home
        }
    }

    func handleNotificationUserInfo(_ userInfo: [AnyHashable: Any]) {
        let type = (userInfo["type"] as? String) ?? ""
        switch type {
        case "new_file":
            selectedTab = .home
            showNewFilesSheet = true
        case "doctor_notif":
            selectedTab = .home
            pendingSubject = userInfo["subject"] as? String
            pendingDoctor = userInfo["doctor"] as? String
            pendingSection = "🔔 Notifications"
        case "poll":
            selectedTab = .hub
            activeHubRoute = .vote
        case "weekly_task":
            selectedTab = .hub
            activeHubRoute = .weeklyTasks
        case "chat":
            selectedTab = .community
        default:
            selectedTab = .home
        }
    }
}
