import Foundation

/// Mirrors the dynamic Firebase RTDB node structure:
/// `database[subjectName]` has `doctors: [String]` and `[doctorName]: { root: [CourseItem] }`
struct CourseItem: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var type: String // "folder", "file", "notif", "video", "audio", "image"
    var link: String?
    var ts: Double?
    var date: String?
    var fullDate: Double?
    var children: [CourseItem]?

    var isFolder: Bool { type == "folder" }
    var isNotification: Bool { type == "notif" || (link?.hasPrefix("content:") ?? false) }
    var notificationMessage: String {
        if type == "notif" { return name }
        return (link ?? "").replacingOccurrences(of: "content:", with: "")
    }
}

struct SubjectNode: Codable, Hashable {
    var doctors: [String]
    var doctorRoots: [String: [CourseItem]]

    init(doctors: [String] = [], doctorRoots: [String: [CourseItem]] = [:]) {
        self.doctors = doctors
        self.doctorRoots = doctorRoots
    }
}

struct GeneralBroadcast: Codable, Equatable {
    var active: Bool = false
    var title: String = ""
    var body: String = ""
    var timestamp: Double = 0
}

struct RecentUpdate: Identifiable, Codable, Equatable {
    var id: String
    var doctor: String
    var subject: String
    var timestamp: Double
    var message: String
}

struct QuickLinkItem: Identifiable, Codable, Equatable {
    var id: Double
    var icon: String
    var title: String
    var desc: String?
    var url: String
}

struct PollOption: Identifiable, Codable, Equatable {
    var id: Int { index }
    var index: Int
    var text: String
    var votes: Int
}

struct ActivePoll: Codable, Equatable {
    var id: String
    var question: String
    var options: [PollOptionRaw]
    var endsAt: Double
    var ended: Bool
}

struct PollOptionRaw: Codable, Equatable {
    var text: String
    var votes: Int
}

struct WeeklyTaskItem: Identifiable, Codable, Equatable {
    var id: String
    var text: String
    var deadline: String?
    var link: String?
    var active: Bool?
    var createdAt: Double?
    var createdAtText: String?
}

struct AdminEntry: Codable, Equatable {
    var email: String
    var type: String // "general" or "subject"
    var subject: String?
}

struct ScopeConfig: Codable {
    var botName: String = "2nd MEC T2"
    var botStatus: String = "Online"
    var botIcon: String = "🎓"
    var botImage: String = ""
    var bgImage: String = ""
    var appName: String = "ORVIX EDU"
    var appIcon: String = ""
    var appVersion: Int = 1
    var themeColor: String = "#3b82f6"
    var englishFont: String = "'Inter', sans-serif"
    var arabicFont: String = "'Cairo', sans-serif"
    var welcomeMessage: String = ""
    var admins: [String] = []
    var subjectAdminEntries: [AdminEntry] = []
    var subjectAdmins: [String: [String]] = [:]
    var latestNotificationUpdate: Double = 0
    var recentUpdates: [RecentUpdate] = []
    var generalBroadcast: GeneralBroadcast = GeneralBroadcast()
    var quickLinks: [QuickLinkItem] = []
    var activePoll: ActivePoll?
    var weeklyTaskSections: [String] = []
    var weeklyTasks: [String: [WeeklyTaskItem]] = [:]
    var gradeConfig: [String: Int] = [:]
    var database: [String: SubjectNode] = [:]
}

struct OfflineSettings: Codable, Equatable {
    var autoDownload: Bool = true
    var wifiOnly: Bool = true
    var downloadPdf: Bool = true
    var downloadImages: Bool = true
    var downloadAudios: Bool = true
    var downloadVideos: Bool = false
}

struct OfflineFileRecord: Identifiable, Codable, Equatable {
    var id: String
    var driveId: String?
    var url: String
    var name: String
    var diskName: String
    var localRelativePath: String
    var sizeBytes: Int64
    var date: Double
    var type: String
}

struct FavoriteFile: Identifiable, Codable, Equatable {
    var id: String
    var name: String
    var link: String
}

struct SearchResultItem: Identifiable {
    let id: String
    let type: String
    let name: String
    let path: [String]
    let link: String?
    let ts: Double?
}
