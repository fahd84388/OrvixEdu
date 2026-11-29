import SwiftUI

struct VotePollView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var myVoteIndex: Int?
    @State private var nowDate = Date()

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var theme: AppTheme {
        AppTheme(isDark: appState.isDarkMode, accent: Color(hex: appState.accentHex))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                theme.background.ignoresSafeArea()

                ScrollView {
                    if let poll = appState.config.activePoll,
                       !poll.question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                       !poll.options.isEmpty {
                        pollContent(poll)
                    } else {
                        OrvixEmptyState(
                            systemImage: "chart.bar.doc.horizontal",
                            title: appState.t("vote_empty"),
                            subtitle: appState.language == .arabic ? "تحقق لاحقاً عند نشر تصويت جديد." : "Check back later when a new poll is published.",
                            theme: theme
                        )
                    }
                }
                .padding(14)
            }
            .navigationTitle(appState.t("vote_title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button(appState.t("close")) { dismiss() } }
            }
            .onReceive(timer) { nowDate = $0 }
            .onAppear { loadSavedVote() }
        }
    }

    private func loadSavedVote() {
        guard let poll = appState.config.activePoll else { return }
        let key = appState.scopedKey("uniBot_poll_vote_\(poll.id)")
        if UserDefaults.standard.object(forKey: key) != nil {
            myVoteIndex = UserDefaults.standard.integer(forKey: key)
        } else {
            myVoteIndex = nil
        }
    }

    private func pollContent(_ poll: ActivePoll) -> some View {
        let nowMs = nowDate.timeIntervalSince1970 * 1000
        let isEnded = poll.ended || nowMs >= poll.endsAt
        let voted = myVoteIndex != nil
        let showResults = voted || isEnded
        let totalVotes = max(1, poll.options.reduce(0) { $0 + $1.votes })
        let maxVotes = poll.options.map(\.votes).max() ?? 0
        let remainingSec = max(0, Int((poll.endsAt - nowMs) / 1000))

        return VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text(isEnded ? "🏁 VOTE ENDED" : "🗳️ ACTIVE VOTE")
                    .font(.caption2.weight(.heavy))
                    .foregroundStyle(isEnded ? .green : theme.accent)
                Text(poll.question)
                    .font(.title3.weight(.heavy))
                    .foregroundStyle(theme.textPrimary)
                if !isEnded {
                    Text("⏱ Expires in \(remainingSec / 60)m \(remainingSec % 60)s")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(theme.textSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(theme.accent.opacity(0.3)))

            ForEach(Array(poll.options.enumerated()), id: \.offset) { idx, opt in
                let pct = showResults ? Double(opt.votes) / Double(totalVotes) : 0.0
                let isMine = myVoteIndex == idx
                let isWinner = isEnded && opt.votes == maxVotes && opt.votes > 0

                Button {
                    if !voted && !isEnded {
                        castVote(index: idx, poll: poll)
                    }
                } label: {
                    ZStack(alignment: .leading) {
                        GeometryReader { geo in
                            if showResults {
                                RoundedRectangle(cornerRadius: 12)
                                    .fill((isMine ? theme.accent : (isWinner ? Color.green : theme.textSecondary)).opacity(0.2))
                                    .frame(width: geo.size.width * pct)
                            }
                        }
                        HStack {
                            Image(systemName: isMine ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(isMine ? theme.accent : theme.textSecondary)
                            Text(opt.text)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(theme.textPrimary)
                            Spacer()
                            if showResults {
                                VStack(alignment: .trailing) {
                                    Text("\(Int((pct * 100).rounded()))%")
                                        .font(.subheadline.weight(.heavy))
                                        .foregroundStyle(theme.textPrimary)
                                    Text("\(opt.votes) votes")
                                        .font(.caption2)
                                        .foregroundStyle(theme.textSecondary)
                                }
                            }
                        }
                        .padding(14)
                    }
                    .background(theme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(isMine ? theme.accent : theme.border, lineWidth: isMine ? 1.5 : 1))
                }
                .disabled(voted || isEnded)
            }

            if voted && !isEnded {
                Text("✅ Your vote has been recorded.")
                    .font(.caption)
                    .foregroundStyle(.green)
            } else if isEnded {
                Text("📊 Total votes: \(poll.options.reduce(0) { $0 + $1.votes })")
                    .font(.caption)
                    .foregroundStyle(theme.textSecondary)
            }
        }
    }

    private func castVote(index: Int, poll: ActivePoll) {
        myVoteIndex = index
        UserDefaults.standard.set(index, forKey: appState.scopedKey("uniBot_poll_vote_\(poll.id)"))
        HapticService.notify(.success)
        Task {
            if let updated = try? await WorkerAPIService.shared.votePoll(scopeKey: appState.scope.scopeKey, pollId: poll.id, optionIndex: index) {
                appState.config.activePoll = updated
            }
        }
    }
}
