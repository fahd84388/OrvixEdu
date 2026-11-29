import SwiftUI

struct WeeklyTasksView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var selectedSection = "1"
    @State private var adminSection = "1"
    @State private var taskText = ""
    @State private var deadlineDate = Date().addingTimeInterval(86400 * 3)
    @State private var includeDeadline = false
    @State private var activationLink = ""
    @State private var isActiveLink = false
    @State private var isSaving = false
    @State private var safariURL: URL?

    private var sections: [String] {
        appState.config.weeklyTaskSections.isEmpty ? ["1", "2", "3", "4", "5", "6"] : appState.config.weeklyTaskSections
    }

    private var theme: AppTheme {
        AppTheme(isDark: appState.isDarkMode, accent: Color(hex: appState.accentHex))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                theme.background.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 12) {
                        if appState.hasAdminAccess {
                            adminAddCard
                        } else {
                            HStack {
                                Text("Section").font(.subheadline.weight(.bold)).foregroundStyle(theme.accent)
                                Spacer()
                                Picker("Section", selection: $selectedSection) {
                                    ForEach(sections, id: \.self) { Text("Section \($0)").tag($0) }
                                }
                            }
                            .padding(12)
                            .background(theme.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                        }

                        let visibleSections = appState.hasAdminAccess ? sections : [selectedSection]
                        ForEach(visibleSections, id: \.self) { sec in
                            let tasks = filteredTasks(for: sec)
                            if !tasks.isEmpty || appState.hasAdminAccess {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("📂 Section \(sec)")
                                        .font(.caption.weight(.heavy))
                                        .foregroundStyle(theme.accent)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(theme.accent.opacity(0.14))
                                        .clipShape(Capsule())

                                    if tasks.isEmpty {
                                        Text("No tasks yet.")
                                            .font(.caption)
                                            .foregroundStyle(theme.textSecondary)
                                            .padding(.vertical, 6)
                                    } else {
                                        ForEach(tasks) { t in
                                            taskCard(t, section: sec)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(14)
                }
            }
            .navigationTitle(appState.t("wt_title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button(appState.t("close")) { dismiss() } }
            }
            .sheet(isPresented: Binding(get: { safariURL != nil }, set: { if !$0 { safariURL = nil } })) {
                if let safariURL { SafariBrowserView(url: safariURL) }
            }
        }
    }

    private func filteredTasks(for section: String) -> [WeeklyTaskItem] {
        let raw = appState.config.weeklyTasks[section] ?? []
        if appState.hasAdminAccess { return raw }
        let now = Date()
        let iso = ISO8601DateFormatter()
        return raw.filter { item in
            guard let dl = item.deadline, !dl.isEmpty else { return true }
            if let dt = iso.date(from: dl) ?? parseLocalDateTime(dl) {
                return now < dt
            }
            return true
        }
    }

    private func parseLocalDateTime(_ s: String) -> Date? {
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd'T'HH:mm"
        return fmt.date(from: s)
    }

    private func taskCard(_ t: WeeklyTaskItem, section: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(t.text)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(theme.textPrimary)

            if let dl = t.deadline, !dl.isEmpty {
                Text("⏱ Deadline: \(dl.replacingOccurrences(of: "T", with: " "))")
                    .font(.caption2)
                    .foregroundStyle(.orange)
            }

            HStack {
                if let link = t.link, !link.isEmpty, (t.active ?? false), let url = URL(string: link) {
                    Button {
                        safariURL = url
                    } label: {
                        Label("Open Submission Link", systemImage: "arrow.up.right.square")
                            .font(.caption.weight(.bold))
                    }
                    .buttonStyle(.borderedProminent)
                }
                Spacer()
                if appState.hasAdminAccess {
                    Button(role: .destructive) {
                        Task { await deleteTask(id: t.id, section: section) }
                    } label: {
                        Image(systemName: "trash").font(.caption)
                    }
                }
            }
        }
        .padding(12)
        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(theme.border))
    }

    private var adminAddCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Add Task to Section")
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(theme.accent)

            Picker("Section", selection: $adminSection) {
                ForEach(sections, id: \.self) { Text("Section \($0)").tag($0) }
            }

            TextField("Write weekly task...", text: $taskText, axis: .vertical)
                .lineLimit(2...4)
                .inputStyle(theme: theme)

            Toggle("Set Deadline", isOn: $includeDeadline)
            if includeDeadline {
                DatePicker("Deadline", selection: $deadlineDate)
            }

            TextField("Submission Link (optional)", text: $activationLink)
                .inputStyle(theme: theme)
            Toggle("Active Submission Link", isOn: $isActiveLink)

            HStack(spacing: 10) {
                Button {
                    Task { await addTask() }
                } label: {
                    Text(isSaving ? "Saving..." : "Add Task")
                        .fontWeight(.bold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(theme.accent.gradient)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .disabled(taskText.trimmingCharacters(in: .whitespaces).isEmpty || isSaving)

                Button {
                    Task { await notifyStudents() }
                } label: {
                    Text("Notify")
                        .fontWeight(.bold)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)
                        .background(Color.green.gradient)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
        }
        .padding(14)
        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(theme.accent.opacity(0.35)))
    }

    private func addTask() async {
        let text = taskText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        isSaving = true
        defer { isSaving = false }

        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd'T'HH:mm"
        let item = WeeklyTaskItem(
            id: "wt_\(Int(Date().timeIntervalSince1970 * 1000))",
            text: text,
            deadline: includeDeadline ? fmt.string(from: deadlineDate) : nil,
            link: activationLink.trimmingCharacters(in: .whitespaces),
            active: isActiveLink,
            createdAt: Date().timeIntervalSince1970 * 1000
        )

        var updated = appState.config
        var list = updated.weeklyTasks[adminSection] ?? []
        list.insert(item, at: 0)
        updated.weeklyTasks[adminSection] = list
        try? await appState.saveConfigToCloud(updated)
        taskText = ""
        activationLink = ""
        HapticService.notify(.success)
    }

    private func deleteTask(id: String, section: String) async {
        var updated = appState.config
        updated.weeklyTasks[section] = (updated.weeklyTasks[section] ?? []).filter { $0.id != id }
        try? await appState.saveConfigToCloud(updated)
    }

    private func notifyStudents() async {
        try? await WorkerAPIService.shared.sendNotification(
            scopeKey: appState.scope.scopeKey,
            adminEmail: appState.currentEmail,
            adminPassword: appState.currentPassword,
            subject: "",
            title: "📋 Weekly Tasks Updated",
            body: "Check Weekly Tasks for Section \(adminSection)",
            data: ["type": "weekly_task"]
        )
        HapticService.notify(.success)
    }
}
