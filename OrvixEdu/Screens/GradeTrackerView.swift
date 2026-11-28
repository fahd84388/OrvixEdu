import SwiftUI

struct GradeTrackerView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @StateObject private var vm = GradeTrackerViewModel()

    private var theme: AppTheme {
        AppTheme(isDark: appState.isDarkMode, accent: Color(hex: appState.accentHex))
    }

    private var courses: [(id: String, name: String, max: Int)] {
        let cfg = appState.config.gradeConfig
        return appState.config.database.keys.sorted().map { name in
            (id: vm.safeKey(name), name: name, max: cfg[name] ?? 0)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                theme.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 14) {
                        loginPanel
                        if vm.loggedStudentCode != nil {
                            summaryCard
                            coursesList
                        }
                    }
                    .padding(14)
                }
            }
            .navigationTitle(appState.t("gt_title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(appState.t("close")) { dismiss() }
                }
            }
            .task {
                await vm.loadSavedSession(appState: appState)
            }
        }
    }

    private var loginPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(appState.t("gt_verify_title"))
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(theme.accent)
            Text(appState.t("gt_verify_sub"))
                .font(.caption)
                .foregroundStyle(theme.textSecondary)

            TextField("Student Code", text: $vm.studentCode)
                .inputStyle(theme: theme)
            SecureField("Password", text: $vm.password)
                .inputStyle(theme: theme)

            HStack(spacing: 10) {
                Button {
                    Task { await vm.login(appState: appState) }
                } label: {
                    HStack {
                        if vm.isLoading { ProgressView().tint(.white) }
                        Text(appState.t("gt_login")).fontWeight(.bold)
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(theme.accent.gradient)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .disabled(vm.isLoading)

                if vm.loggedStudentCode != nil {
                    Button(appState.t("gt_logout")) {
                        vm.logout(appState: appState)
                    }
                    .buttonStyle(.bordered)
                }
            }

            if !vm.statusMessage.isEmpty {
                Text(vm.statusMessage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(vm.loggedStudentCode != nil ? .green : .orange)
            }
        }
        .padding(14)
        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(theme.border))
    }

    private var summaryCard: some View {
        let totalMax = 750.0
        let total = courses.reduce(0.0) { $0 + (vm.scores[$1.id] ?? 0) }
        let pct = (total / totalMax) * 100.0
        let band = GradeBand.evaluate(score: total, max: totalMax)
        let passed = courses.filter { ($0.max > 0) && (((vm.scores[$0.id] ?? 0) / Double($0.max)) * 100 >= 50) }.count
        let failed = courses.filter { ($0.max > 0) && ((vm.scores[$0.id] ?? 0) > 0) && (((vm.scores[$0.id] ?? 0) / Double($0.max)) * 100 < 50) }.count

        return VStack(spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("TOTAL SCORE")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(theme.textSecondary)
                    Text("\(Int(total)) / 750")
                        .font(.title.weight(.black).monospacedDigit())
                        .foregroundStyle(theme.textPrimary)
                    Text(band.labelAr)
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .background(Color(hex: band.hexColor).opacity(0.18))
                        .foregroundStyle(Color(hex: band.hexColor))
                        .clipShape(Capsule())
                }
                Spacer()
                VStack(alignment: .trailing) {
                    Text(String(format: "%.1f%%", pct))
                        .font(.title2.weight(.heavy).monospacedDigit())
                        .foregroundStyle(Color(hex: band.hexColor))
                    Text("Percentage")
                        .font(.caption2)
                        .foregroundStyle(theme.textSecondary)
                }
            }

            HStack(spacing: 10) {
                statBox(value: "\(Int(totalMax - total))", label: "Remaining", color: .blue)
                statBox(value: "\(passed)", label: "Passed", color: .green)
                statBox(value: "\(failed)", label: "Failed", color: .red)
            }

            ProgressView(value: min(1.0, total / (totalMax * 0.5)))
                .tint(pct >= 50 ? .green : .red)
        }
        .padding(14)
        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(theme.border))
    }

    private func statBox(value: String, label: String, color: Color) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.headline.weight(.heavy)).foregroundStyle(color)
            Text(label).font(.caption2).foregroundStyle(theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(theme.surfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var coursesList: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(appState.t("gt_subjects"))
                .font(.subheadline.weight(.bold))
                .foregroundStyle(theme.textPrimary)

            ForEach(courses, id: \.id) { c in
                let sc = vm.scores[c.id] ?? 0
                let band = GradeBand.evaluate(score: sc, max: Double(c.max))
                let pct = c.max > 0 ? (sc / Double(c.max)) : 0
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(c.name).font(.subheadline.weight(.bold)).foregroundStyle(theme.textPrimary)
                            Text("out of \(c.max > 0 ? "\(c.max)" : "—")").font(.caption2).foregroundStyle(theme.textSecondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("\(sc, specifier: "%.1f")").font(.headline.weight(.heavy)).foregroundStyle(Color(hex: band.hexColor))
                            Text(c.max > 0 ? String(format: "%.1f%%", pct * 100) : "—").font(.caption2).foregroundStyle(theme.textSecondary)
                        }
                    }
                    ProgressView(value: min(max(pct, 0), 1))
                        .tint(Color(hex: band.hexColor))
                }
                .padding(12)
                .background(theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(theme.border))
            }
        }
    }
}
