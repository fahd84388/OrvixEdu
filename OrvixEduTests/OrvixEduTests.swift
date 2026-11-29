import XCTest
@testable import OrvixEdu

final class OrvixEduTests: XCTestCase {
    func testScopeKeyGeneration() {
        let mech = AcademicScope(department: "هندسة ميكانيكية (Mechanical)", program: nil, year: "second", term: "term2")
        XCTAssertEqual(mech.scopeKey, "ميكانيكا__second__term2")
        XCTAssertEqual(mech.displayBotName, "2nd MEC T2")

        let prep = AcademicScope(department: "اعدادي عام (Preparatory)", program: nil, year: "third", term: "term1")
        XCTAssertEqual(prep.scopeKey, "اعدادي__prep__term1")
        XCTAssertEqual(prep.displayBotName, "Prep T1")
    }

    func testCalculatorEngineMathAndTrig() async throws {
        try await MainActor.run {
            let calc = CalculatorEngine()
            calc.isDeg = true
            let s = try calc.evaluateExpression("sin(30)+cos(60)")
            XCTAssertEqual(s, 1.0, accuracy: 1e-9)

            let p = try calc.evaluateExpression("2^3+sqrt(16)")
            XCTAssertEqual(p, 12.0, accuracy: 1e-9)

            let f = try calc.evaluateExpression("fact(5)")
            XCTAssertEqual(f, 120.0, accuracy: 1e-9)
        }
    }

    func testSearchNormalizationArabicToEnglish() async {
        await MainActor.run {
            let vm = HomeViewModel()
            let normalized = vm.normalizeText("محاضرة ترمودايناميك واحد")
            XCTAssertTrue(normalized.contains("lec"))
            XCTAssertTrue(normalized.contains("thermodynamics"))
            XCTAssertTrue(normalized.contains("1"))
        }
    }

    func testGradeEvaluationBands() {
        XCTAssertEqual(GradeBand.evaluate(score: 90, max: 100).labelAr, "امتياز")
        XCTAssertEqual(GradeBand.evaluate(score: 78, max: 100).labelAr, "جيد جداً")
        XCTAssertEqual(GradeBand.evaluate(score: 68, max: 100).labelAr, "جيد")
        XCTAssertEqual(GradeBand.evaluate(score: 52, max: 100).labelAr, "مقبول")
        XCTAssertEqual(GradeBand.evaluate(score: 40, max: 100).labelAr, "راسب")
    }

    func testFirebaseConfigParsingWithNestedStringifiedData() throws {
        let innerJSON = """
        {
          "botName": "2nd MEC T2",
          "admins": ["admin@feng.bu.edu.eg"],
          "subjectAdmins": {"doc,one@feng,bu,edu,eg": ["Thermodynamics"]},
          "database": {
            "Thermodynamics": {
              "doctors": ["Dr. Ahmed"],
              "Dr. Ahmed": {
                "root": [
                  {"id": "f1", "name": "Lectures", "type": "folder", "children": [
                    {"id": "lec1", "name": "Lec 1.pdf", "type": "file", "link": "https://drive.google.com/file/d/abc123/view"}
                  ]}
                ]
              }
            }
          }
        }
        """
        let raw: [String: Any] = ["data": innerJSON]
        let cfg = FirebaseRTDBService.shared.parseScopeConfig(from: raw, scopeKey: "ميكانيكا__second__term2")
        XCTAssertEqual(cfg.botName, "2nd MEC T2")
        XCTAssertTrue(cfg.admins.contains("admin@feng.bu.edu.eg"))
        XCTAssertEqual(cfg.subjectAdmins["doc.one@feng.bu.edu.eg"], ["Thermodynamics"])
        XCTAssertEqual(cfg.database["Thermodynamics"]?.doctors, ["Dr. Ahmed"])
        XCTAssertEqual(cfg.database["Thermodynamics"]?.doctorRoots["Dr. Ahmed"]?.first?.children?.first?.name, "Lec 1.pdf")
    }

    func testDriveURLResolution() async {
        await MainActor.run {
            let mgr = OfflineStorageManager.shared
            let id = mgr.extractDriveId(from: "https://drive.google.com/file/d/1AbCdEfGhI/view?usp=sharing")
            XCTAssertEqual(id, "1AbCdEfGhI")
            let dl = mgr.directDownloadURL(for: "https://drive.google.com/file/d/1AbCdEfGhI/view")
            XCTAssertEqual(dl?.absoluteString, "https://drive.usercontent.google.com/download?id=1AbCdEfGhI&export=download&confirm=t")
        }
    }

    func testScopeURLSinglePercentEncoding() {
        let url = FirebaseRTDBService.shared.scopeBaseURL(scopeKey: "ميكانيكا__second__term2").appendingPathComponent(".json")
        let abs = url.absoluteString
        XCTAssertFalse(abs.contains("%25"), "Scope URL must not be double percent-encoded: \(abs)")
        XCTAssertTrue(abs.hasSuffix("/scopes/%D9%85%D9%8A%D9%83%D8%A7%D9%86%D9%8A%D9%83%D8%A7__second__term2/.json"))
    }

    func testCanonicalDepartmentMapping() {
        XCTAssertEqual(AcademicScope.canonicalDisplayDepartment(for: "ميكانيكا"), "هندسة ميكانيكية (Mechanical)")
        XCTAssertEqual(AcademicScope.canonicalDisplayDepartment(for: "اتصالات"), "هندسة الاتصالات والإلكترونيات (Communications & Electronics)")
        XCTAssertEqual(AcademicScope.canonicalDisplayDepartment(for: "اعدادي"), "اعدادي عام (Preparatory)")
        let parsed = AcademicScope(scopeKey: "اتصالات__first__term1")
        XCTAssertEqual(parsed.scopeKey, "اتصالات__first__term1")
        XCTAssertEqual(parsed.displayBotName, "1st COMM T1")
    }

    func testLiveFirebaseShapesParsing() throws {
        let raw: [String: Any] = [
            "botName": "2nd MEC T2",
            "activePoll": ["question": "", "options": [], "endsAt": 0, "ended": true],
            "quickLinks": [["id": 1777575710355, "icon": "🌐", "title": "Portal", "url": "https://myu.bu.edu.eg/"]],
            "weeklyTasks": [
                "sections": ["1", "2", "3"],
                "tasks": [
                    "1": [["text": "Sheet 1", "createdAt": "30/04/2026, 21:35:41", "deadline": "2026-05-03T00:00", "active": true]]
                ]
            ]
        ]
        let cfg = FirebaseRTDBService.shared.parseScopeConfig(from: raw, scopeKey: "ميكانيكا__second__term2")
        XCTAssertNil(cfg.activePoll)
        XCTAssertEqual(cfg.quickLinks.count, 1)
        XCTAssertEqual(cfg.weeklyTaskSections, ["1", "2", "3"])
        XCTAssertEqual(cfg.weeklyTasks["1"]?.first?.text, "Sheet 1")
        XCTAssertEqual(cfg.weeklyTasks["1"]?.first?.createdAtText, "30/04/2026, 21:35:41")

        let sbJSON = """
        {"activeBoard":"lectures","boards":[{"id":"lectures","name":"جدول المحاضرات","type":"lecture"}],"meta":{"days":["الأحد"],"sections":["1"]},"data":{"الأحد":[{"id":"a1","type":"lecture","subject":"Heat Transfer","from":"9:00 ص","to":"10:30 ص"}]}}
        """.data(using: .utf8)!
        let bundle = try JSONDecoder().decode(ScheduleBundle.self, from: sbJSON)
        XCTAssertEqual(bundle.boards?.first?.id, "lectures")
        XCTAssertEqual(bundle.data?["الأحد"]?.first?.period, 1)
    }
}
