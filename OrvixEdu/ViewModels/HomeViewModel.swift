import Foundation
import Combine

@MainActor
final class HomeViewModel: ObservableObject {
    @Published var selectedSubject: String?
    @Published var selectedDoctor: String?
    @Published var folderStack: [String] = []
    @Published var searchQuery: String = ""

    private let numberMap: [String: String] = [
        "واحد": "1", "1": "1", "one": "1",
        "ثاني": "2", "اثنين": "2", "2": "2", "two": "2",
        "ثالث": "3", "3": "3", "three": "3",
        "رابع": "4", "4": "4", "four": "4",
        "خامس": "5", "5": "5", "five": "5",
        "سادس": "6", "6": "6", "six": "6",
        "سابع": "7", "7": "7", "seven": "7",
        "ثامن": "8", "8": "8", "eight": "8",
        "تاسع": "9", "9": "9", "nine": "9",
        "عاشر": "10", "10": "10", "ten": "10"
    ]

    private let transliterationMap: [String: String] = [
        "كترك": "electric", "كتريك": "electric", "الكترك": "electric machines",
        "ماشين": "machine", "ماشينس": "machines", "فلويد": "fluid", "فل": "fluid",
        "هيدروليك": "hydraulics", "ديزاين": "design", "دزاين": "design",
        "هات": "heat", "ترانسفر": "transfer", "سيركويت": "circuit",
        "سيجنال": "signal", "ساينس": "science", "ميكانيكا": "mechanics",
        "ميكانيك": "mechanics", "ترمودايناميك": "thermodynamics",
        "دايناميك": "dynamics", "استاتيك": "statics", "فزياء": "physics",
        "كيمياء": "chemistry", "رياضيات": "mathematics", "رسم": "drawing",
        "محاضره": "lec", "محاضرة": "lec", "محاضرات": "lec", "لايكتشر": "lec",
        "شيت": "sheet", "شيتات": "sheet", "حل": "sol", "حلول": "sol",
        "كويز": "quiz", "اسايمنت": "assignment", "لاب": "lab",
        "فاينل": "final", "ميد": "midterm", "بوربوينت": "ppt",
        "ورد": "word", "اكسل": "excel", "صور": "images", "فديو": "video", "نوت": "notes"
    ]

    func syncSelection(with database: [String: SubjectNode]) {
        let subjects = database.keys.sorted()
        if let cur = selectedSubject, database[cur] == nil {
            selectedSubject = nil
            selectedDoctor = nil
            folderStack = []
        }
        if selectedSubject == nil, let first = subjects.first {
            selectedSubject = first
            selectedDoctor = database[first]?.doctors.first
            folderStack = []
        }
        if let sub = selectedSubject, let node = database[sub] {
            if let doc = selectedDoctor, !node.doctors.contains(doc) {
                selectedDoctor = node.doctors.first
                folderStack = []
            } else if selectedDoctor == nil {
                selectedDoctor = node.doctors.first
                folderStack = []
            }
        }
    }

    func selectSubject(_ subject: String, in database: [String: SubjectNode]) {
        selectedSubject = subject
        selectedDoctor = database[subject]?.doctors.first
        folderStack = []
        HapticService.selection()
    }

    func selectDoctor(_ doctor: String) {
        selectedDoctor = doctor
        folderStack = []
        HapticService.selection()
    }

    func pushFolder(_ folderName: String) {
        folderStack.append(folderName)
        HapticService.selection()
    }

    func popFolder() {
        guard !folderStack.isEmpty else { return }
        folderStack.removeLast()
        HapticService.selection()
    }

    func currentItems(in database: [String: SubjectNode]) -> [CourseItem] {
        guard let sub = selectedSubject, let doc = selectedDoctor,
              var items = database[sub]?.doctorRoots[doc] else {
            return []
        }
        for folderName in folderStack {
            if let folder = items.first(where: { $0.isFolder && $0.name == folderName }) {
                items = folder.children ?? []
            } else {
                return []
            }
        }
        return items
    }

    func normalizeText(_ text: String) -> String {
        var tokens = text.lowercased().components(separatedBy: .whitespacesAndNewlines)
        tokens = tokens.map { tok in
            if let num = numberMap[tok] { return num }
            if let tr = transliterationMap[tok] { return tr }
            return tok
        }
        return tokens.joined(separator: " ")
    }

    func searchFiles(in database: [String: SubjectNode]) -> [SearchResultItem] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.count >= 2 else { return [] }
        let normalizedQuery = normalizeText(q)

        var results: [SearchResultItem] = []
        func walk(_ items: [CourseItem], path: [String]) {
            for item in items {
                let nextPath = path + [item.name]
                if item.isFolder {
                    if let children = item.children { walk(children, path: nextPath) }
                } else if !item.isNotification {
                    let normName = normalizeText(item.name)
                    if normName.contains(normalizedQuery) || item.name.localizedCaseInsensitiveContains(q) {
                        results.append(SearchResultItem(
                            id: item.id,
                            type: item.type,
                            name: item.name,
                            path: nextPath,
                            link: item.link,
                            ts: item.ts
                        ))
                    }
                }
            }
        }

        for (subject, node) in database {
            for doc in node.doctors {
                if let root = node.doctorRoots[doc] {
                    walk(root, path: [subject, doc])
                }
            }
        }
        return results
    }

    func recentFiles24h(from database: [String: SubjectNode]) -> [SearchResultItem] {
        let cutoffMs = (Date().timeIntervalSince1970 - 86400) * 1000
        var results: [SearchResultItem] = []

        func walk(_ items: [CourseItem], path: [String]) {
            for item in items {
                let nextPath = path + [item.name]
                if item.isFolder {
                    if let children = item.children { walk(children, path: nextPath) }
                } else if !item.isNotification, let ts = item.ts, ts >= cutoffMs {
                    results.append(SearchResultItem(
                        id: item.id,
                        type: item.type,
                        name: item.name,
                        path: nextPath,
                        link: item.link,
                        ts: ts
                    ))
                }
            }
        }

        for (subject, node) in database {
            for doc in node.doctors {
                if let root = node.doctorRoots[doc] {
                    walk(root, path: [subject, doc])
                }
            }
        }
        return results.sorted { ($0.ts ?? 0) > ($1.ts ?? 0) }
    }

    func fileIconName(for fileName: String) -> String {
        let n = fileName.lowercased()
        if n.hasSuffix(".pdf") { return "doc.richtext.fill" }
        if [".ppt", ".pptx"].contains(where: { n.hasSuffix($0) }) { return "rectangle.fill.on.rectangle.angled.fill" }
        if [".doc", ".docx"].contains(where: { n.hasSuffix($0) }) { return "doc.text.fill" }
        if [".xls", ".xlsx", ".csv"].contains(where: { n.hasSuffix($0) }) { return "tablecells.fill" }
        if [".jpg", ".jpeg", ".png", ".webp", ".gif"].contains(where: { n.hasSuffix($0) }) { return "photo.fill" }
        if [".mp4", ".mkv", ".mov", ".avi"].contains(where: { n.hasSuffix($0) }) { return "play.rectangle.fill" }
        if [".mp3", ".wav", ".m4a", ".ogg"].contains(where: { n.hasSuffix($0) }) { return "waveform.circle.fill" }
        return "doc.fill"
    }
}
