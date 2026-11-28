import SwiftUI

// MARK: - 0. Settings Tab
struct AdminSettingsTabView: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var vm: AdminViewModel
    @State private var botName = ""
    @State private var botStatus = ""

    var body: some View {
        Form {
            Section("Scope Branding") {
                TextField("Scope Display Name", text: $botName)
                TextField("Status Text", text: $botStatus)
                Button("Save Settings") {
                    var cfg = appState.config
                    cfg.botName = botName.isEmpty ? appState.scope.displayBotName : botName
                    cfg.botStatus = botStatus.isEmpty ? "Online" : botStatus
                    Task {
                        try? await appState.saveConfigToCloud(cfg)
                        vm.statusMessage = "✅ Settings saved"
                    }
                }
            }
        }
        .onAppear {
            botName = appState.config.botName
            botStatus = appState.config.botStatus
        }
    }
}

// MARK: - 1. Notifications Tab
struct AdminNotificationsTabView: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var vm: AdminViewModel
    @State private var subject = ""
    @State private var doctor = ""
    @State private var message = ""

    var body: some View {
        Form {
            Section("Send Doctor Notification") {
                Picker("Subject", selection: $subject) {
                    Text("-- Select Subject --").tag("")
                    ForEach(appState.config.database.keys.sorted(), id: \.self) { Text($0).tag($0) }
                }
                Picker("Doctor", selection: $doctor) {
                    Text("-- Select Doctor --").tag("")
                    ForEach(appState.config.database[subject]?.doctors ?? [], id: \.self) { Text($0).tag($0) }
                }
                TextField("Notification Message", text: $message, axis: .vertical).lineLimit(3...6)
                Button("Send Notification") {
                    Task {
                        await vm.sendDoctorNotification(subject: subject, doctor: doctor, message: message, appState: appState)
                        message = ""
                    }
                }
                .disabled(subject.isEmpty || doctor.isEmpty || message.isEmpty)
            }
        }
    }
}

// MARK: - 2. Broadcast Tab
struct AdminBroadcastTabView: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var vm: AdminViewModel
    @State private var title = ""
    @State private var bodyText = ""

    var body: some View {
        Form {
            Section("Broadcast (Pinned Banner)") {
                TextField("Title", text: $title)
                TextField("Body", text: $bodyText, axis: .vertical).lineLimit(3...6)
                Button("Post Broadcast") {
                    Task { await vm.postBroadcast(title: title, body: bodyText, appState: appState) }
                }
                .disabled(title.isEmpty || bodyText.isEmpty)

                if appState.config.generalBroadcast.active {
                    Button("Delete Broadcast", role: .destructive) {
                        Task { await vm.deleteBroadcast(appState: appState) }
                        title = ""
                        bodyText = ""
                    }
                }
            }
        }
        .onAppear {
            title = appState.config.generalBroadcast.title
            bodyText = appState.config.generalBroadcast.body
        }
    }
}

// MARK: - 4. App Settings Tab (Owner)
struct AdminAppSettingsTabView: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var vm: AdminViewModel
    @State private var appName = ""

    var body: some View {
        Form {
            Section("App Branding (Owner)") {
                TextField("App Name", text: $appName)
                Button("Update App Settings") {
                    var cfg = appState.config
                    cfg.appName = appName
                    cfg.appVersion += 1
                    Task { try? await appState.saveConfigToCloud(cfg); vm.statusMessage = "✅ Updated" }
                }
            }
        }
        .onAppear { appName = appState.config.appName }
    }
}

// MARK: - 6. Vote / Poll Tab
struct AdminVoteTabView: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var vm: AdminViewModel
    @State private var question = ""
    @State private var options = ["Option 1", "Option 2"]
    @State private var durationValue = 10
    @State private var durationUnit = 60

    var body: some View {
        Form {
            if let active = appState.config.activePoll, !active.ended {
                Section("Active Poll") {
                    Text(active.question).font(.headline)
                    Button("End Vote Now", role: .destructive) {
                        Task { await vm.endPollNow(appState: appState) }
                    }
                }
            }
            Section("New Vote") {
                TextField("Poll Question", text: $question, axis: .vertical)
                ForEach(options.indices, id: \.self) { idx in
                    TextField("Option \(idx + 1)", text: $options[idx])
                }
                Button("+ Add Option") { options.append("Option \(options.count + 1)") }
                Stepper("Duration: \(durationValue)", value: $durationValue, in: 1...90)
                Picker("Unit", selection: $durationUnit) {
                    Text("Minutes").tag(60)
                    Text("Hours").tag(3600)
                    Text("Days").tag(86400)
                }
                Button("Send Poll") {
                    Task {
                        await vm.sendPoll(question: question, options: options, durationSeconds: durationValue * durationUnit, appState: appState)
                        question = ""
                    }
                }
            }
        }
    }
}

// MARK: - 7. Quick Links Tab
struct AdminLinksTabView: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var vm: AdminViewModel
    @State private var icon = "🔐"
    @State private var title = ""
    @State private var desc = ""
    @State private var url = ""

    var body: some View {
        Form {
            Section("Add Quick Link") {
                Picker("Icon", selection: $icon) {
                    ForEach(["🔐", "🌐", "🏆", "📋"], id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.segmented)
                TextField("Title", text: $title)
                TextField("Description (optional)", text: $desc)
                TextField("https://...", text: $url).keyboardType(.URL).textInputAutocapitalization(.never)
                Button("Add Link") {
                    Task {
                        await vm.addQuickLink(icon: icon, title: title, desc: desc, url: url, appState: appState)
                        title = ""; desc = ""; url = ""
                    }
                }
                .disabled(title.isEmpty || url.isEmpty)
            }
            Section("Current Links") {
                ForEach(appState.config.quickLinks) { link in
                    HStack {
                        Text("\(link.icon) \(link.title)")
                        Spacer()
                        Button(role: .destructive) {
                            Task { await vm.deleteQuickLink(id: link.id, appState: appState) }
                        } label: { Image(systemName: "trash") }
                    }
                }
            }
        }
    }
}

// MARK: - 8. Ops Tab
struct AdminOpsTabView: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var vm: AdminViewModel
    @Environment(\.openURL) private var openURL

    var body: some View {
        let subjectsCount = appState.config.database.count
        let doctorsCount = appState.config.database.values.reduce(0) { $0 + $1.doctors.count }
        let filesCount = countFiles(appState.config.database)

        return Form {
            Section("Scope Statistics") {
                LabeledContent("Subjects", value: "\(subjectsCount)")
                LabeledContent("Doctors", value: "\(doctorsCount)")
                LabeledContent("Files", value: "\(filesCount)")
                LabeledContent("Recent Updates", value: "\(appState.config.recentUpdates.count)")
                Button("Refresh Sync") { Task { await appState.fetchConfigNow() } }
            }
            Section("بوت واتساب الإدارة") {
                Text("افتح الشات لرفع المحاضرات والملفات من واتساب (للأدمنز والدكاترة المعتمدين).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("💬 فتح بوت واتساب الإدارة") {
                    openURL(AppConfig.whatsAppAdminBotURL)
                }
            }
        }
    }

    private func countFiles(_ db: [String: SubjectNode]) -> Int {
        func walk(_ items: [CourseItem]) -> Int {
            items.reduce(0) { acc, item in
                acc + (item.isFolder ? walk(item.children ?? []) : 1)
            }
        }
        return db.values.reduce(0) { acc, sub in
            acc + sub.doctorRoots.values.reduce(0) { $0 + walk($1) }
        }
    }
}

// MARK: - 9. Chat Members Tab
struct AdminChatMembersTabView: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var vm: AdminViewModel

    var body: some View {
        List(vm.chatMembers) { m in
            VStack(alignment: .leading, spacing: 3) {
                Text(m.name ?? "Student").font(.headline)
                if let phone = m.phone { Text("📞 \(phone)").font(.caption) }
                if let email = m.email { Text("📧 \(email)").font(.caption).foregroundStyle(.blue) }
                if let code = m.student_code, !code.isEmpty { Text("🎓 \(code)").font(.caption).foregroundStyle(.purple) }
            }
        }
        .refreshable { await vm.loadChatMembers(appState: appState) }
        .task { await vm.loadChatMembers(appState: appState) }
    }
}

// MARK: - 10. Admins Permission Management (Owner)
struct AdminAdminsTabView: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var vm: AdminViewModel
    @State private var emailInput = ""
    @State private var level = "scope"
    @State private var chosenSubjects: Set<String> = []

    var body: some View {
        Form {
            Section("Assign Admin Permission") {
                Picker("Scope", selection: $vm.managedScopeKey) {
                    ForEach(vm.availableScopeKeys, id: \.self) { sk in
                        Text(AcademicScope.buildDisplayName(scopeKey: sk)).tag(sk)
                    }
                }
                .onChange(of: vm.managedScopeKey) { _, _ in
                    Task { await vm.loadManagedScopePermissions() }
                }

                TextField("student@feng.bu.edu.eg", text: $emailInput)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)

                Picker("Level", selection: $level) {
                    Text("Whole Scope Admin").tag("scope")
                    Text("Subject Admin").tag("subject")
                }

                if level == "subject" {
                    ForEach(vm.managedScopeSubjects, id: \.self) { sub in
                        Toggle(sub, isOn: Binding(
                            get: { chosenSubjects.contains(sub) },
                            set: { on in if on { chosenSubjects.insert(sub) } else { chosenSubjects.remove(sub) } }
                        ))
                    }
                }

                Button("Save Admin Permission") {
                    Task {
                        await vm.saveAdminPermission(email: emailInput, level: level, chosenSubjects: Array(chosenSubjects), appState: appState)
                        emailInput = ""
                        chosenSubjects = []
                    }
                }
            }

            Section("Current Admins") {
                ForEach(vm.managedAdmins, id: \.self) { em in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(em).font(.subheadline.weight(.bold))
                            Text("Whole Scope Admin").font(.caption2).foregroundStyle(.green)
                        }
                        Spacer()
                        Button("Revoke", role: .destructive) {
                            Task { await vm.revokeAdmin(email: em, level: "scope", appState: appState) }
                        }.font(.caption)
                    }
                }
                ForEach(vm.managedSubjectAdmins.keys.sorted(), id: \.self) { em in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(em).font(.subheadline.weight(.bold))
                            Text("Subjects: \((vm.managedSubjectAdmins[em] ?? []).joined(separator: ", "))")
                                .font(.caption2).foregroundStyle(.orange)
                        }
                        Spacer()
                        Button("Revoke", role: .destructive) {
                            Task { await vm.revokeAdmin(email: em, level: "subject", appState: appState) }
                        }.font(.caption)
                    }
                }
            }

            Section("WhatsApp Bot Admins") {
                ForEach(vm.waBindings) { b in
                    VStack(alignment: .leading, spacing: 2) {
                        Text("+\(b.wa_id)").font(.subheadline.weight(.bold))
                        Text((b.scopes ?? []).joined(separator: ", ")).font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .task { await vm.loadAdminsManagement(appState: appState) }
    }
}

// MARK: - 11. Audit Log Tab
struct AdminAuditTabView: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var vm: AdminViewModel

    var body: some View {
        List(vm.auditEntries) { entry in
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(entry.action ?? "CHANGE") · \(entry.target ?? "")")
                        .font(.caption.weight(.bold))
                        .foregroundStyle((entry.action ?? "").contains("DELETE") ? .red : .blue)
                    Text(entry.details ?? "").font(.caption)
                    Text("\(entry.actor ?? "admin") · \(entry.time ?? "")").font(.caption2).foregroundStyle(.secondary)
                }
                Spacer()
                if (entry.hasRestoreData ?? false) && !(entry.restored ?? false) {
                    Button("Restore") {
                        Task { await vm.restoreAudit(entry.id, appState: appState) }
                    }
                    .buttonStyle(.bordered)
                } else if entry.restored == true {
                    Text("Restored").font(.caption2).foregroundStyle(.green)
                }
            }
        }
        .refreshable { await vm.loadAudit(appState: appState) }
        .task { await vm.loadAudit(appState: appState) }
    }
}

// MARK: - 12. Users Directory Tab
struct AdminUsersTabView: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var vm: AdminViewModel
    @State private var selectedUser: RegisteredUserSummary?
    @State private var csvURL: URL?

    var body: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(vm.userDirectoryScopes) { sc in
                        Button("\(sc.displayName) (\(sc.count))") {
                            vm.selectedUserDirScope = sc.scopeKey
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
            }

            if let cur = vm.userDirectoryScopes.first(where: { $0.scopeKey == vm.selectedUserDirScope }) {
                HStack {
                    Text("\(cur.count) registered (\(vm.totalRegisteredUsers) total)")
                        .font(.caption.weight(.bold))
                    Spacer()
                    Button("Export CSV") { exportCSV(cur) }
                        .font(.caption.weight(.bold))
                }
                .padding(.horizontal, 14)

                List(cur.users) { u in
                    Button {
                        selectedUser = u
                    } label: {
                        HStack(spacing: 10) {
                            UserAvatarView(photoDataURL: u.photo ?? "", gender: u.gender ?? "", size: 36)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(u.name ?? u.username ?? "Student").font(.subheadline.weight(.bold))
                                Text(u.email ?? "").font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .sheet(item: $selectedUser) { u in
            NavigationStack {
                Form {
                    LabeledContent("Name", value: u.name ?? "—")
                    LabeledContent("Email", value: u.email ?? "—")
                    LabeledContent("Phone", value: u.phone ?? "—")
                    LabeledContent("Account Type", value: u.accountType ?? "student")
                    LabeledContent("Department", value: u.department ?? "—")
                    LabeledContent("Program", value: u.program ?? "—")
                    LabeledContent("Year", value: u.year ?? "—")
                    LabeledContent("Scope", value: u.scopeKey ?? "—")
                }
                .navigationTitle("Student Details")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Close") { selectedUser = nil }
                    }
                }
            }
        }
        .sheet(isPresented: Binding(get: { csvURL != nil }, set: { if !$0 { csvURL = nil } })) {
            if let csvURL { ShareSheet(items: [csvURL]) }
        }
        .task { await vm.loadUsersDirectory(appState: appState) }
    }

    private func exportCSV(_ scope: UsersDirectoryScopeGroup) {
        var lines = ["name,email,phone,accountType,gender,department,program,year,scopeKey"]
        for u in scope.users {
            let row = [u.name, u.email, u.phone, u.accountType, u.gender, u.department, u.program, u.year, u.scopeKey]
                .map { "\"\(($0 ?? "").replacingOccurrences(of: "\"", with: "\"\""))\"" }
                .joined(separator: ",")
            lines.append(row)
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("users_\(scope.scopeKey).csv")
        try? ("\u{FEFF}" + lines.joined(separator: "\r\n")).write(to: url, atomically: true, encoding: .utf8)
        csvURL = url
    }
}
