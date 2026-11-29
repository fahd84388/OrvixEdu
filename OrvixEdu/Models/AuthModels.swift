import Foundation

enum AccountType: String, Codable, CaseIterable {
    case student
    case teacher
}

struct AcademicScope: Codable, Equatable, Hashable {
    var department: String
    var program: String?
    var year: String
    var term: String

    init(department: String = "ميكانيكا", program: String? = nil, year: String = "second", term: String = "term2") {
        self.department = department
        self.program = program
        self.year = year
        self.term = term
    }

    static let defaultScope = AcademicScope(department: "ميكانيكا", program: nil, year: "second", term: "term2")

    static let allDepartments: [String] = [
        "اعدادي عام (Preparatory)",
        "هندسة ميكانيكية (Mechanical)",
        "هندسة القوى الميكانيكية (Power)",
        "هندسة الإنتاج والتصميم (Production & Design)",
        "هندسة الميكاترونكس (Mechatronics)",
        "هندسة السيارات والجرارات (Automotive)",
        "هندسة كهربائية (Electrical)",
        "هندسة الاتصالات والإلكترونيات (Communications & Electronics)",
        "هندسة القوى والآلات الكهربية (Electrical Power)",
        "هندسة الحاسبات ونظم التحكم (Computer Engineering)",
        "هندسة الذكاء الاصطناعي (AI & Data Science)",
        "هندسة مدنية (Civil)",
        "هندسة إدارة مشروعات التشييد (Construction Management)",
        "هندسة البنية التحتية والمياه (Infrastructure & Water)",
        "هندسة المساحة والجيوماتكس (Surveying & Geomatics)",
        "هندسة معمارية (Architectural)",
        "هندسة الطاقة والطاقة المستدامة (Sustainable Energy)"
    ]

    static let shoubraDepartments: [(name: String, programs: [String])] = [
        ("Department of Basic Engineering Sciences", []),
        ("Department of Electrical Engineering", ["Electrical Power and Machines Engineering"]),
        ("Department of Communications Engineering", ["Communications and Electronics Engineering", "Computer Systems Engineering"]),
        ("Department of Mechanical Engineering", ["Mechanical Production and Design Engineering", "Mechanical Power Engineering", "Mechatronics Engineering"]),
        ("Department of Civil Engineering", ["General Civil Engineering", "Structural Engineering"]),
        ("Department of Architectural Engineering", ["Architectural Engineering"]),
        ("Department of Geomatics Engineering", ["Geomatics Engineering"])
    ]

    static let years: [(value: String, labelEn: String, labelAr: String)] = [
        ("prep", "Preparatory Year", "الفرقة الإعدادية"),
        ("first", "Year 1", "الفرقة الأولى"),
        ("second", "Year 2", "الفرقة الثانية"),
        ("third", "Year 3", "الفرقة الثالثة"),
        ("fourth", "Year 4", "الفرقة الرابعة / التخرج")
    ]

    static let terms: [(value: String, labelEn: String, labelAr: String)] = [
        ("term1", "Term 1", "الترم الأول"),
        ("term2", "Term 2", "الترم الثاني"),
        ("summer", "Summer", "الصيفي")
    ]

    static func normalizeValue(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "\\s+", with: "_", options: .regularExpression)
    }

    static func isPreparatory(_ dep: String) -> Bool {
        let lower = dep.lowercased()
        return normalizeValue(dep) == "اعدادي" || lower.contains("اعدادي") || lower.contains("basic engineering")
    }

    static func mapDepartmentToKey(_ depName: String) -> String {
        let raw = depName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if raw.contains("اعدادي") || raw.contains("basic engineering") { return "اعدادي" }
        if raw.contains("كهرب") || raw.contains("electrical") { return "كهرباء" }
        if raw.contains("ميكانيك") || raw.contains("mechanical") || raw.contains("قوى ميكانيكية") ||
           raw.contains("power") || raw.contains("انتاج") || raw.contains("ميكاترونكس") || raw.contains("سيارات") {
            return "ميكانيكا"
        }
        if raw.contains("اتصال") || raw.contains("حاسبات") || raw.contains("communications") || raw.contains("computer") {
            return "اتصالات"
        }
        if raw.contains("عمار") || raw.contains("architectural") { return "عمارة" }
        if raw.contains("مدن") || raw.contains("civil") || raw.contains("تشييد") || raw.contains("مساح") ||
           raw.contains("بنية") || raw.contains("geomatics") {
            return "مدني"
        }
        return "ميكانيكا"
    }

    static func canonicalDisplayDepartment(for rawDepartment: String) -> String {
        if allDepartments.contains(rawDepartment) {
            return rawDepartment
        }
        switch mapDepartmentToKey(rawDepartment) {
        case "اعدادي": return "اعدادي عام (Preparatory)"
        case "كهرباء": return "هندسة كهربائية (Electrical)"
        case "اتصالات": return "هندسة الاتصالات والإلكترونيات (Communications & Electronics)"
        case "عمارة": return "هندسة معمارية (Architectural)"
        case "مدني": return "هندسة مدنية (Civil)"
        default: return "هندسة ميكانيكية (Mechanical)"
        }
    }

    init(scopeKey: String) {
        let parts = scopeKey.components(separatedBy: "__")
        let dep = parts.indices.contains(0) ? parts[0] : "ميكانيكا"
        let yr = parts.indices.contains(1) ? parts[1] : "second"
        let tm = parts.indices.contains(2) ? parts[2] : "term2"
        self.init(
            department: Self.canonicalDisplayDepartment(for: dep),
            program: nil,
            year: dep == "اعدادي" ? "prep" : yr,
            term: tm
        )
    }

    var scopeKey: String {
        let depKey = Self.mapDepartmentToKey(department)
        let isPrep = depKey == "اعدادي" || year.lowercased() == "prep"
        let yearKey = isPrep ? "prep" : Self.normalizeValue(year.isEmpty ? "second" : year)
        let termKey = Self.normalizeValue(term.isEmpty ? "term2" : term)
        return "\(depKey)__\(yearKey)__\(termKey)"
    }

    var displayBotName: String {
        Self.buildDisplayName(scopeKey: scopeKey, program: program)
    }

    static func buildDisplayName(scopeKey: String, program: String? = nil) -> String {
        let parts = scopeKey.components(separatedBy: "__")
        let depRaw = (parts.indices.contains(0) ? parts[0] : "").lowercased()
        let yearRaw = (parts.indices.contains(1) ? parts[1] : "second").lowercased()
        let termRaw = (parts.indices.contains(2) ? parts[2] : "term2").lowercased()
        let termStr = (termRaw == "term1" || termRaw == "t1") ? "T1" : (termRaw == "summer" ? "Summer" : "T2")

        if yearRaw == "prep" || depRaw.contains("اعدادي") || depRaw.contains("basic engineering") {
            return "Prep \(termStr)"
        }
        let yearMap = ["first": "1st", "second": "2nd", "third": "3rd", "fourth": "4th"]
        let yearStr = yearMap[yearRaw] ?? "2nd"

        let deptStr: String
        if depRaw.contains("geomatics") || depRaw.contains("مساح") { deptStr = "Geomatics" }
        else if depRaw.contains("architectural") || depRaw.contains("عمار") { deptStr = "ARCH" }
        else if depRaw.contains("civil") || depRaw.contains("مدن") { deptStr = "Civil" }
        else if depRaw.contains("communications") || depRaw.contains("اتصال") || depRaw.contains("حاسبات") { deptStr = "COMM" }
        else if depRaw.contains("electrical") || depRaw.contains("كهرب") { deptStr = "ELEC" }
        else { deptStr = "MEC" }

        var progStr = ""
        if let p = program?.lowercased(), !p.isEmpty, deptStr != "ARCH", deptStr != "Geomatics" {
            if p.contains("power") { progStr = "Power" }
            else if p.contains("electronics") { progStr = "Electronics" }
            else if p.contains("computer") { progStr = "Computer" }
            else if p.contains("production") { progStr = "Production" }
            else if p.contains("mechatronics") { progStr = "Mechatronics" }
            else if p.contains("general") { progStr = "General" }
            else if p.contains("structural") { progStr = "Structural" }
        }
        return [yearStr, deptStr, progStr, termStr].filter { !$0.isEmpty }.joined(separator: " ")
    }
}

struct OrvixUser: Codable, Equatable {
    var name: String
    var username: String
    var email: String
    var phone: String
    var gender: String
    var accountType: String
    var department: String
    var program: String
    var year: String
    var role: String?
    var photo: String
    var verified: Bool
    var scope: AcademicScope?
    var scopeKey: String?
    var registeredAt: Double?

    var isOwner: Bool {
        AppConfig.ownerEmails.contains(email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    var isTeacher: Bool {
        verified && accountType == "teacher"
    }

    var safeUsernameKey: String {
        let base = username.isEmpty ? (email.components(separatedBy: "@").first ?? email) : username
        return base.replacingOccurrences(of: ".", with: "_")
    }
}

struct AppVersionResponse: Codable {
    let versionCode: Int?
    let versionName: String?
    let releaseNotes: String?
    let downloadUrl: String?
}
