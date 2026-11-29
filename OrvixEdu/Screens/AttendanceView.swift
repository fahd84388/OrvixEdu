import SwiftUI

struct AttendanceView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @StateObject private var vm = AttendanceViewModel()

    @State private var csvShareURL: URL?
    @State private var showShare = false

    private var theme: AppTheme {
        AppTheme(isDark: appState.isDarkMode, accent: Color(hex: appState.accentHex))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                theme.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 12) {
                        filterControls

                        if appState.hasAdminAccess {
                            adminAttendanceGrid
                        } else {
                            studentAttendanceList
                        }

                        if !vm.statusText.isEmpty {
                            Text(vm.statusText)
                                .font(.caption)
                                .foregroundStyle(theme.textSecondary)
                        }
                    }
                    .padding(14)
                }
            }
            .navigationTitle(appState.t("att_title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(appState.t("close")) { dismiss() }
                }
            }
            .sheet(isPresented: $showShare) {
                if let csvShareURL {
                    ShareSheet(items: [csvShareURL])
                }
            }
            .task {
                await vm.load(appState: appState)
            }
            .onChange(of: appState.scope.scopeKey) { _, _ in
                vm.selectedSubject = ""
                Task { await vm.load(appState: appState) }
            }
        }
    }

    private var filterControls: some View {
        VStack(spacing: 10) {
            Picker("Mode", selection: $vm.mode) {
                Text("Lectures").tag("lectures")
                Text("Sections").tag("sections")
            }
            .pickerStyle(.segmented)

            HStack {
                Picker("Subject", selection: $vm.selectedSubject) {
                    ForEach(appState.config.database.keys.sorted(), id: \.self) { sub in
                        Text(sub).tag(sub)
                    }
                }
                .frame(maxWidth: .infinity)

                if vm.mode == "sections" {
                    Picker("Section", selection: $vm.selectedSection) {
                        ForEach(1...10, id: \.self) { n in
                            Text("Sec \(n)").tag("\(n)")
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .onChange(of: vm.mode) { _, _ in Task { await vm.load(appState: appState) } }
        .onChange(of: vm.selectedSubject) { _, _ in Task { await vm.load(appState: appState) } }
        .onChange(of: vm.selectedSection) { _, _ in Task { await vm.load(appState: appState) } }
    }

    private var adminAttendanceGrid: some View {
        VStack(spacing: 12) {
            HStack {
                DatePicker("", selection: $vm.selectedDate, displayedComponents: .date)
                    .labelsHidden()
                Stepper("Max: \(vm.maxStudents)", value: $vm.maxStudents, in: 10...600, step: 10)
                Button("Load") {
                    Task { await vm.loadAdminSheet(scopeKey: appState.scope.scopeKey) }
                }
                .buttonStyle(.bordered)
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
                ForEach(1...vm.maxStudents, id: \.self) { num in
                    let isOn = vm.presentNumbers.contains(num)
                    Button {
                        if isOn { vm.presentNumbers.remove(num) }
                        else { vm.presentNumbers.insert(num) }
                        HapticService.selection()
                    } label: {
                        Text("\(num)")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(isOn ? Color.green.opacity(0.25) : Color.red.opacity(0.15))
                            .foregroundStyle(isOn ? .green : .red)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }

            HStack(spacing: 10) {
                Button {
                    Task { await vm.saveAdminSheet(appState: appState) }
                } label: {
                    Text("Save Attendance")
                        .fontWeight(.bold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(theme.accent.gradient)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                Button {
                    Task {
                        if let url = await vm.exportCSV(appState: appState) {
                            csvShareURL = url
                            showShare = true
                        }
                    }
                } label: {
                    Text("Export CSV")
                        .fontWeight(.bold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color.teal.gradient)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
        }
        .padding(12)
        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private var studentAttendanceList: some View {
        VStack(spacing: 8) {
            if vm.studentSessions.isEmpty {
                OrvixEmptyState(
                    systemImage: "person.badge.clock",
                    title: vm.statusText.isEmpty ? "No Attendance Sessions" : vm.statusText,
                    subtitle: "",
                    theme: theme
                )
            } else {
                ForEach(vm.studentSessions, id: \.date) { row in
                    HStack {
                        Text(row.date).font(.subheadline.monospacedDigit())
                        Spacer()
                        Text(row.present ? "✅ Present" : "❌ Absent")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background((row.present ? Color.green : Color.red).opacity(0.15))
                            .foregroundStyle(row.present ? .green : .red)
                            .clipShape(Capsule())
                    }
                    .padding(12)
                    .background(theme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
        }
    }
}
