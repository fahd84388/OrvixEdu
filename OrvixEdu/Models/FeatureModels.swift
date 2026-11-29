import Foundation

// MARK: - Grade Tracker
struct GradeAuthRecord: Codable {
    var passHash: String?
    var failedAttempts: Int?
    var lockUntil: Double?
    var number: Int?
    var studentNo: Int?
    var code: String?

    init(passHash: String? = nil, failedAttempts: Int? = nil, lockUntil: Double? = nil, number: Int? = nil, studentNo: Int? = nil, code: String? = nil) {
        self.passHash = passHash
        self.failedAttempts = failedAttempts
        self.lockUntil = lockUntil
        self.number = number
        self.studentNo = studentNo
        self.code = code
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        passHash = try? c.decode(String.self, forKey: .passHash)
        failedAttempts = try? c.decode(Int.self, forKey: .failedAttempts)
        lockUntil = try? c.decode(Double.self, forKey: .lockUntil)
        code = try? c.decode(String.self, forKey: .code)
        if let n = try? c.decode(Int.self, forKey: .number) {
            number = n
        } else if let s = try? c.decode(String.self, forKey: .number) {
            number = Int(s)
        }
        if let sn = try? c.decode(Int.self, forKey: .studentNo) {
            studentNo = sn
        } else if let s = try? c.decode(String.self, forKey: .studentNo) {
            studentNo = Int(s)
        }
    }
}

struct GradeAuditEntry: Identifiable, Codable {
    var id: String { "\(ts ?? 0)_\(action ?? "")" }
    var action: String?
    var details: String?
    var by: String?
    var ts: Double?
    var time: String?
}

struct GradeSnapshotEntry: Identifiable, Codable {
    var id: String
    var ts: Double?
    var time: String?
    var data: [String: Double]?
}

struct GradeBand {
    let labelAr: String
    let labelEn: String
    let hexColor: String

    static func evaluate(score: Double, max: Double) -> GradeBand {
        guard max > 0 else { return GradeBand(labelAr: "—", labelEn: "—", hexColor: "#64748b") }
        let p = (score / max) * 100.0
        if p >= 85 { return GradeBand(labelAr: "امتياز", labelEn: "Excellent", hexColor: "#22c55e") }
        if p >= 75 { return GradeBand(labelAr: "جيد جداً", labelEn: "Very Good", hexColor: "#3b82f6") }
        if p >= 65 { return GradeBand(labelAr: "جيد", labelEn: "Good", hexColor: "#eab308") }
        if p >= 50 { return GradeBand(labelAr: "مقبول", labelEn: "Pass", hexColor: "#f97316") }
        return GradeBand(labelAr: "راسب", labelEn: "Fail", hexColor: "#ef4444")
    }
}

// MARK: - Schedule
struct ScheduleBoard: Identifiable, Codable, Equatable {
    var id: String
    var name: String
    var type: String // "lectures" or "simple"
}

struct ScheduleMeta: Codable, Equatable {
    var days: [String]
    var sections: [String]
    var boards: [ScheduleBoard]?
    var activeBoard: String?

    static let `default` = ScheduleMeta(
        days: ["الأحد", "الاثنين", "الثلاثاء", "الأربعاء", "الخميس"],
        sections: ["1", "2", "3"],
        boards: [ScheduleBoard(id: "lectures", name: "جدول المحاضرات", type: "lectures")],
        activeBoard: "lectures"
    )
}

struct ScheduleItem: Identifiable, Codable, Equatable {
    var id: String
    var type: String // "lecture" or "section"
    var sec: String?
    var subject: String
    var doctor: String?
    var hall: String?
    var from: String
    var to: String
    var period: Int
    var isActivity: Bool?

    init(
        id: String,
        type: String,
        sec: String? = nil,
        subject: String,
        doctor: String? = nil,
        hall: String? = nil,
        from: String,
        to: String,
        period: Int = 1,
        isActivity: Bool? = nil
    ) {
        self.id = id
        self.type = type
        self.sec = sec
        self.subject = subject
        self.doctor = doctor
        self.hall = hall
        self.from = from
        self.to = to
        self.period = period
        self.isActivity = isActivity
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        type = (try? c.decode(String.self, forKey: .type)) ?? "lecture"
        sec = try? c.decode(String.self, forKey: .sec)
        subject = (try? c.decode(String.self, forKey: .subject)) ?? ""
        doctor = try? c.decode(String.self, forKey: .doctor)
        hall = try? c.decode(String.self, forKey: .hall)
        from = (try? c.decode(String.self, forKey: .from)) ?? ""
        to = (try? c.decode(String.self, forKey: .to)) ?? ""
        if let p = try? c.decode(Int.self, forKey: .period) {
            period = p
        } else if let pStr = try? c.decode(String.self, forKey: .period), let p = Int(pStr) {
            period = p
        } else {
            period = 1
        }
        isActivity = try? c.decode(Bool.self, forKey: .isActivity)
    }
}

struct SimpleScheduleItem: Identifiable, Codable, Equatable {
    var id: String
    var day: String?
    var date: String?
    var subject: String
    var doctor: String?
    var time: String?
}

struct ScheduleBundle: Codable {
    var meta: ScheduleMeta?
    var boards: [ScheduleBoard]?
    var activeBoard: String?
    var data: [String: [ScheduleItem]]?
    var simpleData: [String: [SimpleScheduleItem]]?
}

// MARK: - Community Chat
struct ChatGroup: Identifiable, Codable, Equatable {
    var id: String
    var name: String
}

struct ChatMessage: Identifiable, Codable, Equatable {
    var id: String
    var sender_name: String?
    var sender_phone: String?
    var message_type: String?
    var message_text: String?
    var media_url: String?
    var created_at: Double?
    var reactions: [String: Int]?
}

struct ChatMember: Identifiable, Codable {
    var id: String { "\(phone ?? "")_\(created_at ?? 0)" }
    var name: String?
    var phone: String?
    var email: String?
    var student_code: String?
    var created_at: Double?
}

struct ChatProfile: Codable {
    var name: String
    var phone: String
}

// MARK: - Shoubra AI
struct AIMessageAttachment: Codable, Equatable, Identifiable {
    var id: String = UUID().uuidString
    var name: String
    var mimeType: String
    var base64Data: String
}

struct AIChatMessage: Identifiable, Codable, Equatable {
    var id: String = UUID().uuidString
    var role: String // "user" or "assistant"
    var text: String
    var attachmentNames: [String] = []
    var timestamp: Date = Date()
}

struct AIConversation: Identifiable, Codable, Equatable {
    var id: String
    var title: String
    var messages: [AIChatMessage]
    var ts: Double
}

// MARK: - Voice Notes
struct VoiceNoteRecord: Identifiable, Codable, Equatable {
    var id: Double
    var name: String
    var date: String
    var durationSeconds: Int
    var audioFileName: String
    var transcript: String?
    var summary: String?
}

// MARK: - To-Do
struct TodoItem: Identifiable, Codable, Equatable {
    var id: Double
    var text: String
    var completed: Bool
}

// MARK: - Attendance
struct AttendanceSessionRecord: Codable {
    var ts: Double?
    var by: String?
    var present: [String: Bool]?
}

// MARK: - Admin Audit & Users Directory
struct AdminAuditEntry: Identifiable, Codable {
    var id: String
    var action: String?
    var target: String?
    var details: String?
    var actor: String?
    var time: String?
    var restored: Bool?
    var hasRestoreData: Bool?
}

struct RegisteredUserSummary: Identifiable, Codable {
    var id: String { email ?? UUID().uuidString }
    var name: String?
    var username: String?
    var email: String?
    var phone: String?
    var accountType: String?
    var gender: String?
    var department: String?
    var program: String?
    var year: String?
    var scopeKey: String?
    var photo: String?
    var registeredAt: Double?
    var lastActive: Double?
}

struct UsersDirectoryScopeGroup: Identifiable, Codable {
    var id: String { scopeKey }
    var scopeKey: String
    var displayName: String
    var count: Int
    var users: [RegisteredUserSummary]
}

struct WhatsAppAdminBinding: Identifiable, Codable {
    var id: String { wa_id }
    var wa_id: String
    var scopes: [String]?
    var subjects: [String]?
}
