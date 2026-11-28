import Foundation
import Combine

@MainActor
final class ScheduleViewModel: ObservableObject {
    @Published var meta: ScheduleMeta = .default
    @Published var data: [String: [ScheduleItem]] = [:]
    @Published var simpleData: [String: [SimpleScheduleItem]] = [:]
    @Published var activeBoardId: String = "lectures"
    @Published var activeSection: String = "1"
    @Published var activeDay: String = "الأحد"
    @Published var adminMode: Bool = false
    @Published var isLoading: Bool = false
    @Published var errorMessage: String?

    private var timer: Timer?

    var boards: [ScheduleBoard] {
        meta.boards ?? [ScheduleBoard(id: "lectures", name: "جدول المحاضرات", type: "lectures")]
    }

    func load(scopeKey: String) async {
        isLoading = true
        defer { isLoading = false }
        do {
            let bundle = try await FirebaseRTDBService.shared.fetchScheduleBundle(scopeKey: scopeKey)
            if let m = bundle.meta {
                meta = m
                if let b = m.activeBoard, boards.contains(where: { $0.id == b }) {
                    activeBoardId = b
                }
                if !m.sections.contains(activeSection), let firstSec = m.sections.first {
                    activeSection = firstSec
                }
                if !m.days.contains(activeDay) {
                    let today = currentArabicDay()
                    activeDay = m.days.contains(today) ? today : (m.days.first ?? "الأحد")
                }
            }
            data = bundle.data ?? [:]
            simpleData = bundle.simpleData ?? [:]
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func save(scopeKey: String) async {
        var updatedMeta = meta
        updatedMeta.activeBoard = activeBoardId
        let bundle = ScheduleBundle(meta: updatedMeta, data: data, simpleData: simpleData)
        try? await FirebaseRTDBService.shared.saveScheduleBundle(scopeKey: scopeKey, bundle: bundle)
    }

    func startAutoSync(scopeKey: String) {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: AppConfig.scheduleSyncIntervalSeconds, repeats: true) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                if NetworkMonitor.shared.isConnected {
                    await self.load(scopeKey: scopeKey)
                }
            }
        }
    }

    func stopAutoSync() {
        timer?.invalidate()
        timer = nil
    }

    func itemsForDay(_ day: String) -> [ScheduleItem] {
        (data[day] ?? []).filter {
            $0.type == "lecture" || ($0.type == "section" && ($0.sec ?? "") == activeSection)
        }.sorted { toMinutes($0.from) < toMinutes($1.from) }
    }

    func currentAndNextToday() -> (now: ScheduleItem?, next: ScheduleItem?, progress: Double, minsRemaining: Int) {
        let today = currentArabicDay()
        guard meta.days.contains(today) else { return (nil, nil, 0, 0) }
        let nowMins = currentMinutesOfDay()
        let items = itemsForDay(today)

        var nowItem: ScheduleItem?
        var nextItem: ScheduleItem?
        for item in items {
            let f = toMinutes(item.from)
            let t = toMinutes(item.to)
            if nowMins >= f && nowMins <= t {
                nowItem = item
                break
            }
        }
        for item in items {
            let f = toMinutes(item.from)
            if nowMins < f {
                if nextItem == nil || f < toMinutes(nextItem!.from) {
                    nextItem = item
                }
            }
        }
        var progress = 0.0
        var minsRem = 0
        if let n = nowItem {
            let f = toMinutes(n.from)
            let t = toMinutes(n.to)
            if t > f {
                progress = Double(nowMins - f) / Double(t - f)
                minsRem = max(0, t - nowMins)
            }
        } else if let nx = nextItem {
            minsRem = max(0, toMinutes(nx.from) - nowMins)
        }
        return (nowItem, nextItem, progress, minsRem)
    }

    func currentArabicDay() -> String {
        let weekday = Calendar.current.component(.weekday, from: Date())
        switch weekday {
        case 1: return "الأحد"
        case 2: return "الاثنين"
        case 3: return "الثلاثاء"
        case 4: return "الأربعاء"
        case 5: return "الخميس"
        case 6: return "الجمعة"
        case 7: return "السبت"
        default: return "الأحد"
        }
    }

    func currentMinutesOfDay() -> Int {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: Date())
        return (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
    }

    func toMinutes(_ timeStr: String) -> Int {
        let clean = timeStr.trimmingCharacters(in: .whitespacesAndNewlines)
        let isPM = clean.contains("م") || clean.lowercased().contains("pm")
        let isAM = clean.contains("ص") || clean.lowercased().contains("am")
        let digitsOnly = clean.replacingOccurrences(of: "[^0-9:]", with: "", options: .regularExpression)
        let parts = digitsOnly.split(separator: ":")
        guard let hRaw = parts.first, var h = Int(hRaw) else { return 0 }
        let m = parts.count > 1 ? (Int(parts[1]) ?? 0) : 0
        if isPM && h < 12 { h += 12 }
        else if isAM && h == 12 { h = 0 }
        else if !isPM && !isAM && h < 8 { h += 12 }
        return h * 60 + m
    }

    // MARK: - Admin Mutations
    func addLectureItem(day: String, subject: String, doctor: String, hall: String, from: String, to: String, type: String, section: String, period: Int, scopeKey: String) async {
        let item = ScheduleItem(
            id: "m-\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString.prefix(4))",
            type: type,
            sec: type == "section" ? section : nil,
            subject: subject,
            doctor: doctor,
            hall: hall,
            from: from,
            to: to,
            period: period
        )
        var arr = data[day] ?? []
        arr.append(item)
        arr.sort { toMinutes($0.from) < toMinutes($1.from) }
        data[day] = arr
        activeDay = day
        await save(scopeKey: scopeKey)
    }

    func updateItem(_ updated: ScheduleItem, oldDay: String, newDay: String, scopeKey: String) async {
        if oldDay != newDay {
            data[oldDay] = (data[oldDay] ?? []).filter { $0.id != updated.id }
            var target = data[newDay] ?? []
            target.append(updated)
            target.sort { toMinutes($0.from) < toMinutes($1.from) }
            data[newDay] = target
            activeDay = newDay
        } else {
            var arr = data[newDay] ?? []
            if let idx = arr.firstIndex(where: { $0.id == updated.id }) {
                arr[idx] = updated
            }
            arr.sort { toMinutes($0.from) < toMinutes($1.from) }
            data[newDay] = arr
        }
        await save(scopeKey: scopeKey)
    }

    func deleteItem(id: String, scopeKey: String) async {
        if activeBoardId == "lectures" {
            for day in data.keys {
                data[day] = (data[day] ?? []).filter { $0.id != id }
            }
        } else {
            simpleData[activeBoardId] = (simpleData[activeBoardId] ?? []).filter { $0.id != id }
        }
        await save(scopeKey: scopeKey)
    }

    func addSimpleItem(boardId: String, day: String, date: String, subject: String, doctor: String, time: String, scopeKey: String) async {
        let item = SimpleScheduleItem(
            id: "s-\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString.prefix(4))",
            day: day,
            date: date,
            subject: subject,
            doctor: doctor,
            time: time
        )
        var list = simpleData[boardId] ?? []
        list.insert(item, at: 0)
        simpleData[boardId] = list
        await save(scopeKey: scopeKey)
    }

    func addBoard(name: String, scopeKey: String) async {
        let id = "board_\(Int(Date().timeIntervalSince1970))"
        var bList = boards
        bList.append(ScheduleBoard(id: id, name: name, type: "simple"))
        meta.boards = bList
        simpleData[id] = []
        activeBoardId = id
        await save(scopeKey: scopeKey)
    }

    func addSection(_ sec: String, scopeKey: String) async {
        guard !sec.isEmpty, !meta.sections.contains(sec) else { return }
        meta.sections.append(sec)
        activeSection = sec
        await save(scopeKey: scopeKey)
    }
}
