import SwiftUI

struct ScheduleView: View {
    @EnvironmentObject private var appState: AppState
    @StateObject private var vm = ScheduleViewModel()
    @State private var showAddSheet = false
    @State private var editingItem: (day: String, item: ScheduleItem)?
    @State private var newBoardName = ""
    @State private var showBoardAlert = false
    @State private var newSectionName = ""
    @State private var showSectionAlert = false

    private var theme: AppTheme {
        AppTheme(isDark: appState.isDarkMode, accent: Color(hex: appState.accentHex))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                theme.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 12) {
                        boardSwitcher
                        if vm.activeBoardId == "lectures" {
                            sectionStrip
                            nowAndNextCards
                            dayTabs
                            lecturesTimeline
                        } else {
                            simpleBoardTimeline
                        }
                    }
                    .padding(14)
                }
                .refreshable {
                    await vm.load(scopeKey: appState.scope.scopeKey)
                }
            }
            .navigationTitle(appState.t("sch_title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if appState.hasAdminAccess {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button {
                            vm.adminMode.toggle()
                            HapticService.selection()
                        } label: {
                            Image(systemName: vm.adminMode ? "lock.open.fill" : "key.fill")
                                .foregroundStyle(vm.adminMode ? .green : theme.textSecondary)
                        }
                        if vm.adminMode {
                            Button {
                                showAddSheet = true
                            } label: {
                                Image(systemName: "plus.circle.fill")
                            }
                        }
                    }
                }
            }
            .sheet(isPresented: $showAddSheet) {
                ScheduleAddItemSheet(vm: vm)
                    .environmentObject(appState)
            }
            .sheet(isPresented: Binding(
                get: { editingItem != nil },
                set: { if !$0 { editingItem = nil } }
            )) {
                if let pair = editingItem {
                    ScheduleEditItemSheet(vm: vm, originalDay: pair.day, item: pair.item)
                        .environmentObject(appState)
                }
            }
            .alert("إضافة قسم للجدول", isPresented: $showBoardAlert) {
                TextField("مثال: جدول الميد", text: $newBoardName)
                Button(appState.t("cancel"), role: .cancel) { newBoardName = "" }
                Button(appState.t("save")) {
                    let name = newBoardName.trimmingCharacters(in: .whitespaces)
                    newBoardName = ""
                    guard !name.isEmpty else { return }
                    Task { await vm.addBoard(name: name, scopeKey: appState.scope.scopeKey) }
                }
            }
            .alert("إضافة سكشن", isPresented: $showSectionAlert) {
                TextField("رقم السكشن", text: $newSectionName)
                Button(appState.t("cancel"), role: .cancel) { newSectionName = "" }
                Button(appState.t("save")) {
                    let s = newSectionName.trimmingCharacters(in: .whitespaces)
                    newSectionName = ""
                    Task { await vm.addSection(s, scopeKey: appState.scope.scopeKey) }
                }
            }
            .task {
                await vm.load(scopeKey: appState.scope.scopeKey)
                vm.startAutoSync(scopeKey: appState.scope.scopeKey)
            }
            .onChange(of: appState.scope.scopeKey) { _, newKey in
                Task {
                    await vm.load(scopeKey: newKey)
                    vm.startAutoSync(scopeKey: newKey)
                }
            }
            .onDisappear { vm.stopAutoSync() }
        }
    }

    private var boardSwitcher: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(vm.boards) { b in
                    let active = vm.activeBoardId == b.id
                    Button {
                        vm.activeBoardId = b.id
                        HapticService.selection()
                    } label: {
                        Text(b.name)
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(active ? theme.accent.opacity(0.2) : theme.surface)
                            .foregroundStyle(active ? theme.accent : theme.textPrimary)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(active ? theme.accent : theme.border))
                    }
                }
                if vm.adminMode {
                    Button {
                        showBoardAlert = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.caption.weight(.bold))
                            .padding(8)
                            .background(theme.surface)
                            .clipShape(Circle())
                    }
                }
            }
        }
    }

    private var sectionStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(vm.meta.sections, id: \.self) { sec in
                    let active = vm.activeSection == sec
                    Button {
                        vm.activeSection = sec
                        HapticService.selection()
                    } label: {
                        Text(appState.language == .arabic ? "سكشن \(sec)" : "Sec \(sec)")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(active ? theme.accent : theme.surface)
                            .foregroundStyle(active ? .white : theme.textSecondary)
                            .clipShape(Capsule())
                    }
                }
                if vm.adminMode {
                    Button {
                        showSectionAlert = true
                    } label: {
                        Image(systemName: "plus.circle")
                            .foregroundStyle(theme.accent)
                    }
                }
            }
        }
    }

    private var nowAndNextCards: some View {
        let status = vm.currentAndNextToday()
        return VStack(spacing: 8) {
            if let now = status.now {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label("الآن · \(now.hall ?? "")", systemImage: "dot.radiowaves.left.and.right")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.green)
                        Spacer()
                        Text("⏱ \(status.minsRemaining) د")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(theme.accent)
                    }
                    Text(now.subject)
                        .font(.headline)
                        .foregroundStyle(theme.textPrimary)
                    Text("👨‍🏫 \(now.doctor ?? "—")  •  🕐 \(now.from) – \(now.to)")
                        .font(.caption)
                        .foregroundStyle(theme.textSecondary)
                    ProgressView(value: min(max(status.progress, 0), 1))
                        .tint(.green)
                }
                .padding(12)
                .background(theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.green.opacity(0.35)))
            } else {
                HStack {
                    Text("☕")
                        .font(.title2)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(appState.language == .arabic ? "لا توجد محاضرة حالياً" : "No Lecture Right Now")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(theme.textPrimary)
                        Text(appState.language == .arabic ? "استغل الوقت في المذاكرة" : "Great time to review notes")
                            .font(.caption)
                            .foregroundStyle(theme.textSecondary)
                    }
                    Spacer()
                }
                .padding(12)
                .background(theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(theme.border))
            }

            if let next = status.next {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(appState.language == .arabic ? "المحاضرة التالية" : "Next Up")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(theme.accent)
                        Text(next.subject)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(theme.textPrimary)
                        Text("\(next.from) – \(next.to) \(next.hall.map { "· \($0)" } ?? "")")
                            .font(.caption2)
                            .foregroundStyle(theme.textSecondary)
                    }
                    Spacer()
                    VStack {
                        Text("\(status.minsRemaining)")
                            .font(.title3.weight(.heavy).monospacedDigit())
                            .foregroundStyle(theme.accent)
                        Text(appState.language == .arabic ? "دقيقة" : "min")
                            .font(.caption2)
                            .foregroundStyle(theme.textSecondary)
                    }
                }
                .padding(12)
                .background(theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(theme.border))
            }
        }
    }

    private var dayTabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(vm.meta.days, id: \.self) { day in
                    let active = vm.activeDay == day
                    let count = vm.itemsForDay(day).count
                    Button {
                        vm.activeDay = day
                        HapticService.selection()
                    } label: {
                        HStack(spacing: 5) {
                            Text(day)
                            if count > 0 {
                                Text("\(count)")
                                    .font(.caption2.weight(.bold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(active ? Color.white.opacity(0.25) : theme.accent.opacity(0.2))
                                    .clipShape(Capsule())
                            }
                        }
                        .font(.subheadline.weight(.bold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(active ? theme.accent : theme.surface)
                        .foregroundStyle(active ? .white : theme.textPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
        }
    }

    private var lecturesTimeline: some View {
        let items = vm.itemsForDay(vm.activeDay)
        return VStack(spacing: 10) {
            if items.isEmpty {
                OrvixEmptyState(
                    systemImage: "sun.max.fill",
                    title: appState.language == .arabic ? "يومك حر!" : "Free Day!",
                    subtitle: appState.language == .arabic ? "لا توجد محاضرات أو سكاشن في هذا اليوم." : "No lectures or sections scheduled for this day.",
                    theme: theme
                )
                .background(theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            } else {
                ForEach(items) { item in
                    HStack(spacing: 12) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(item.type == "lecture" ? theme.accent : Color.purple)
                            .frame(width: 4)

                        VStack(alignment: .leading, spacing: 5) {
                            Text(item.type == "lecture" ? "📖 محاضرة للكل" : "👥 سكشن \(item.sec ?? "")")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background((item.type == "lecture" ? theme.accent : Color.purple).opacity(0.15))
                                .foregroundStyle(item.type == "lecture" ? theme.accent : Color.purple)
                                .clipShape(Capsule())

                            Text(item.subject)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(theme.textPrimary)

                            HStack(spacing: 10) {
                                if let doc = item.doctor, !doc.isEmpty {
                                    Text("👨‍🏫 \(doc)")
                                }
                                if let hall = item.hall, !hall.isEmpty {
                                    Text("🚪 \(hall)")
                                }
                            }
                            .font(.caption2)
                            .foregroundStyle(theme.textSecondary)
                        }

                        Spacer()

                        VStack(alignment: .trailing, spacing: 4) {
                            Text(item.from).font(.caption.weight(.bold))
                            Text(item.to).font(.caption2).foregroundStyle(theme.textSecondary)

                            if vm.adminMode {
                                HStack(spacing: 6) {
                                    Button {
                                        editingItem = (vm.activeDay, item)
                                    } label: {
                                        Image(systemName: "pencil").font(.caption)
                                    }
                                    Button(role: .destructive) {
                                        Task { await vm.deleteItem(id: item.id, scopeKey: appState.scope.scopeKey) }
                                    } label: {
                                        Image(systemName: "trash").font(.caption)
                                    }
                                }
                                .padding(.top, 4)
                            }
                        }
                    }
                    .padding(12)
                    .background(theme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(theme.border))
                }
            }
        }
    }

    private var simpleBoardTimeline: some View {
        let items = vm.simpleData[vm.activeBoardId] ?? []
        return VStack(spacing: 10) {
            if items.isEmpty {
                OrvixEmptyState(
                    systemImage: "calendar.badge.exclamationmark",
                    title: "لا توجد عناصر",
                    subtitle: "أضف مواعيد لهذا القسم من وضع الإدارة",
                    theme: theme
                )
            } else {
                ForEach(items) { item in
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(item.day ?? "—") · \(item.date ?? "—")")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(theme.accent)
                            Text(item.subject)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(theme.textPrimary)
                            HStack(spacing: 8) {
                                if let t = item.time, !t.isEmpty { Text("🕐 \(t)") }
                                if let d = item.doctor, !d.isEmpty { Text("👨‍🏫 \(d)") }
                            }
                            .font(.caption2)
                            .foregroundStyle(theme.textSecondary)
                        }
                        Spacer()
                        if vm.adminMode {
                            Button(role: .destructive) {
                                Task { await vm.deleteItem(id: item.id, scopeKey: appState.scope.scopeKey) }
                            } label: {
                                Image(systemName: "trash")
                            }
                        }
                    }
                    .padding(12)
                    .background(theme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
            }
        }
    }
}

private struct ScheduleAddItemSheet: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var vm: ScheduleViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var subject = ""
    @State private var doctor = ""
    @State private var hall = ""
    @State private var day = "الأحد"
    @State private var dateStr = ""
    @State private var fromTime = "9:00 ص"
    @State private var toTime = "10:30 ص"
    @State private var type = "lecture"
    @State private var section = "1"
    @State private var period = 1

    var body: some View {
        NavigationStack {
            Form {
                TextField("المادة", text: $subject)
                TextField("الدكتور / المعيد", text: $doctor)
                if vm.activeBoardId == "lectures" {
                    TextField("القاعة / المعمل", text: $hall)
                    Picker("اليوم", selection: $day) {
                        ForEach(vm.meta.days, id: \.self) { Text($0).tag($0) }
                    }
                    TextField("من (مثال 9:00 ص)", text: $fromTime)
                    TextField("إلى (مثال 10:30 ص)", text: $toTime)
                    Picker("النوع", selection: $type) {
                        Text("محاضرة").tag("lecture")
                        Text("سكشن").tag("section")
                    }
                    if type == "section" {
                        Picker("السكشن", selection: $section) {
                            ForEach(vm.meta.sections, id: \.self) { Text("سكشن \($0)").tag($0) }
                        }
                    }
                    Stepper("الفترة: \(period)", value: $period, in: 1...8)
                } else {
                    TextField("التاريخ (YYYY-MM-DD)", text: $dateStr)
                    TextField("اليوم", text: $day)
                    TextField("الوقت", text: $fromTime)
                }
            }
            .navigationTitle("إضافة موعد")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(appState.t("cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(appState.t("save")) {
                        Task {
                            if vm.activeBoardId == "lectures" {
                                await vm.addLectureItem(day: day, subject: subject, doctor: doctor, hall: hall, from: fromTime, to: toTime, type: type, section: section, period: period, scopeKey: appState.scope.scopeKey)
                            } else {
                                await vm.addSimpleItem(boardId: vm.activeBoardId, day: day, date: dateStr, subject: subject, doctor: doctor, time: fromTime, scopeKey: appState.scope.scopeKey)
                            }
                            dismiss()
                        }
                    }
                    .disabled(subject.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                day = vm.activeDay
                section = vm.activeSection
            }
        }
    }
}

private struct ScheduleEditItemSheet: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var vm: ScheduleViewModel
    let originalDay: String
    @State var item: ScheduleItem
    @State private var selectedDay: String = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                TextField("المادة", text: $item.subject)
                TextField("الدكتور", text: Binding(get: { item.doctor ?? "" }, set: { item.doctor = $0 }))
                TextField("القاعة", text: Binding(get: { item.hall ?? "" }, set: { item.hall = $0 }))
                Picker("اليوم", selection: $selectedDay) {
                    ForEach(vm.meta.days, id: \.self) { Text($0).tag($0) }
                }
                TextField("من", text: $item.from)
                TextField("إلى", text: $item.to)
                Stepper("الفترة: \(item.period)", value: $item.period, in: 1...8)
            }
            .navigationTitle("تعديل المحاضرة")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(appState.t("cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(appState.t("save")) {
                        Task {
                            await vm.updateItem(item, oldDay: originalDay, newDay: selectedDay, scopeKey: appState.scope.scopeKey)
                            dismiss()
                        }
                    }
                }
            }
            .onAppear { selectedDay = originalDay }
        }
    }
}
