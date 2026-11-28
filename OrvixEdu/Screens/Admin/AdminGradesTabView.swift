import SwiftUI
import UniformTypeIdentifiers

struct AdminGradesTabView: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var vm: AdminViewModel

    @State private var maxScores: [String: String] = [:]
    @State private var selectedSubject = ""
    @State private var showAuthCSV = false
    @State private var showGradesCSV = false
    @State private var exportURL: URL?

    private var theme: AppTheme {
        AppTheme(isDark: appState.isDarkMode, accent: Color(hex: appState.accentHex))
    }

    private var visibleSubjects: [String] {
        let all = appState.config.database.keys.sorted()
        if let allowed = appState.allowedAdminSubjects {
            return all.filter { allowed.contains($0) }
        }
        return all
    }

    private var totalConfigured: Int {
        visibleSubjects.reduce(0) { $0 + (Int(maxScores[$1] ?? "") ?? 0) }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                // Max Scores Card
                VStack(alignment: .leading, spacing: 10) {
                    Text("Subject Max Scores (Total 750)").font(.subheadline.weight(.bold))
                    ForEach(visibleSubjects, id: \.self) { sub in
                        HStack {
                            Text(sub).font(.caption.weight(.semibold))
                            Spacer()
                            TextField("0", text: Binding(
                                get: { maxScores[sub] ?? "\(appState.config.gradeConfig[sub] ?? 0)" },
                                set: { maxScores[sub] = $0 }
                            ))
                            .keyboardType(.numberPad)
                            .frame(width: 72)
                            .multilineTextAlignment(.center)
                            .inputStyle(theme: theme)
                        }
                    }
                    HStack {
                        Text("Total").fontWeight(.bold)
                        Spacer()
                        Text("\(totalConfigured) / 750")
                            .fontWeight(.heavy)
                            .foregroundStyle(totalConfigured == 750 ? .green : .orange)
                    }
                    Button("Save Grade Config") {
                        Task { await saveGradeConfig() }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(14)
                .background(theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 14))

                // Student Accounts Import
                VStack(alignment: .leading, spacing: 8) {
                    Text("Student Accounts").font(.subheadline.weight(.bold))
                    Text("Import CSV: number, code, password").font(.caption).foregroundStyle(theme.textSecondary)
                    Button("Import Accounts CSV") { showAuthCSV = true }.buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 14))

                // Grades Import / Release / Rollback
                VStack(alignment: .leading, spacing: 10) {
                    Text("Import, Release & Rollback").font(.subheadline.weight(.bold))
                    Picker("Subject", selection: $selectedSubject) {
                        Text("-- Select Subject --").tag("")
                        ForEach(visibleSubjects, id: \.self) { Text($0).tag($0) }
                    }
                    .onChange(of: selectedSubject) { _, sub in
                        Task { await vm.loadGradeAuditAndStatus(subjectName: sub, appState: appState) }
                    }

                    HStack {
                        Button("Upload Grades CSV") { showGradesCSV = true }
                            .buttonStyle(.borderedProminent)
                            .disabled(selectedSubject.isEmpty)

                        Button("Export CSV") {
                            Task { await exportSubjectGrades() }
                        }
                        .buttonStyle(.bordered)
                        .disabled(selectedSubject.isEmpty)
                    }

                    if !selectedSubject.isEmpty {
                        Text("Status: \(vm.gradeReleasePublished ? "PUBLISHED" : "HIDDEN") • Snapshot: \(vm.latestSnapshotTime)")
                            .font(.caption2)
                            .foregroundStyle(vm.gradeReleasePublished ? .green : .red)

                        HStack {
                            Button("Publish") { Task { await vm.setSubjectRelease(true, subjectName: selectedSubject, appState: appState) } }
                                .buttonStyle(.borderedProminent)
                            Button("Hide") { Task { await vm.setSubjectRelease(false, subjectName: selectedSubject, appState: appState) } }
                                .buttonStyle(.bordered)
                            Button("Rollback", role: .destructive) { Task { await vm.rollbackGrades(subjectName: selectedSubject, appState: appState) } }
                                .buttonStyle(.bordered)
                        }
                    }
                }
                .padding(14)
                .background(theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 14))

                // Audit Log
                VStack(alignment: .leading, spacing: 6) {
                    Text("Recent Grade Audit Log").font(.subheadline.weight(.bold))
                    ForEach(vm.gradeAudit.prefix(12)) { entry in
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(entry.action ?? "Action") · \(entry.details ?? "")").font(.caption.weight(.semibold))
                            Text("\(entry.by ?? "admin") · \(entry.time ?? "")").font(.caption2).foregroundStyle(theme.textSecondary)
                        }
                        .padding(.vertical, 4)
                        Divider()
                    }
                }
                .padding(14)
                .background(theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .padding(14)
        }
        .fileImporter(isPresented: $showAuthCSV, allowedContentTypes: [.commaSeparatedText, .plainText]) { res in
            if case .success(let url) = res {
                let acc = url.startAccessingSecurityScopedResource()
                defer { if acc { url.stopAccessingSecurityScopedResource() } }
                if let text = try? String(contentsOf: url, encoding: .utf8) {
                    Task { await vm.importAccountsCSV(text, appState: appState) }
                }
            }
        }
        .fileImporter(isPresented: $showGradesCSV, allowedContentTypes: [.commaSeparatedText, .plainText]) { res in
            if case .success(let url) = res {
                let acc = url.startAccessingSecurityScopedResource()
                defer { if acc { url.stopAccessingSecurityScopedResource() } }
                if let text = try? String(contentsOf: url, encoding: .utf8) {
                    Task { await vm.importGradesCSV(text, subjectName: selectedSubject, appState: appState) }
                }
            }
        }
        .sheet(isPresented: Binding(get: { exportURL != nil }, set: { if !$0 { exportURL = nil } })) {
            if let exportURL { ShareSheet(items: [exportURL]) }
        }
        .task {
            for s in visibleSubjects { maxScores[s] = "\(appState.config.gradeConfig[s] ?? 0)" }
            await vm.loadGradeAuditAndStatus(subjectName: selectedSubject, appState: appState)
        }
    }

    private func saveGradeConfig() async {
        guard totalConfigured == 750 else {
            vm.statusMessage = "❌ Total must equal 750 (currently \(totalConfigured))"
            return
        }
        var cfg = appState.config
        for s in visibleSubjects {
            cfg.gradeConfig[s] = Int(maxScores[s] ?? "") ?? 0
        }
        try? await appState.saveConfigToCloud(cfg)
        vm.statusMessage = "✅ Grade config saved"
    }

    private func exportSubjectGrades() async {
        let key = GradeTrackerViewModel().safeKey(selectedSubject)
        let records = (try? await FirebaseRTDBService.shared.fetchAllGradeRecords(scopeKey: appState.scope.scopeKey)) ?? [:]
        var rows = ["code,score"]
        for (code, map) in records {
            if let sc = map[key], sc > 0 {
                rows.append("\(code),\(sc)")
            }
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("coursework_\(key).csv")
        try? rows.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        exportURL = url
    }
}
