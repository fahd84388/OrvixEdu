import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var network: NetworkMonitor
    @EnvironmentObject private var offlineManager: OfflineStorageManager
    @EnvironmentObject private var router: DeepLinkRouter

    @StateObject private var vm = HomeViewModel()
    @State private var viewerItem: CourseItem?
    @State private var noticeAlertItem: CourseItem?
    @State private var shareFileURL: URL?
    @State private var showShareSheet = false

    private var theme: AppTheme {
        AppTheme(isDark: appState.isDarkMode, accent: Color(hex: appState.accentHex))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                theme.background.ignoresSafeArea()

                VStack(spacing: 0) {
                    topHeaderBar
                    searchBarSection

                    ScrollView {
                        VStack(spacing: 12) {
                            if appState.config.generalBroadcast.active {
                                broadcastBanner
                            }

                            let subjects = appState.config.database.keys.sorted()
                            if subjects.isEmpty && appState.isSyncing {
                                VStack(spacing: 12) {
                                    ProgressView()
                                    Text(appState.t("loading"))
                                        .font(.caption)
                                        .foregroundStyle(theme.textSecondary)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 48)
                            } else if subjects.isEmpty {
                                OrvixEmptyState(
                                    systemImage: "books.vertical",
                                    title: appState.t("home_no_subjects"),
                                    subtitle: appState.t("home_no_subjects_sub"),
                                    theme: theme
                                )
                            } else {
                                subjectsStrip(subjects: subjects)
                                doctorsAndSectionsGrid
                                filesListSection
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.bottom, 24)
                    }
                    .refreshable {
                        await appState.fetchConfigNow()
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $viewerItem) { item in
                FileViewerSheet(item: item)
                    .environmentObject(appState)
                    .environmentObject(offlineManager)
            }
            .sheet(isPresented: $router.showNewFilesSheet) {
                NewFilesSheet(homeVM: vm) { selected in
                    handleItemTap(selected)
                }
                .environmentObject(appState)
            }
            .sheet(isPresented: $showShareSheet) {
                if let shareFileURL {
                    ShareSheet(items: [shareFileURL])
                }
            }
            .alert(appState.t("home_badge_notif"), isPresented: Binding(
                get: { noticeAlertItem != nil },
                set: { if !$0 { noticeAlertItem = nil } }
            )) {
                Button(appState.t("close"), role: .cancel) { noticeAlertItem = nil }
            } message: {
                Text(noticeAlertItem?.notificationMessage ?? "")
            }
            .onAppear {
                vm.syncSelection(with: appState.config.database)
                consumePendingDeepLink()
            }
            .onChange(of: appState.config.database) { _, newDB in
                vm.syncSelection(with: newDB)
            }
            .onChange(of: appState.scope.scopeKey) { _, _ in
                vm.folderStack = []
                vm.searchQuery = ""
                vm.selectedSubject = nil
                vm.selectedDoctor = nil
                vm.syncSelection(with: appState.config.database)
            }
            .onChange(of: router.pendingSubject) { _, _ in
                consumePendingDeepLink()
            }
        }
    }

    private func consumePendingDeepLink() {
        guard let sub = router.pendingSubject else { return }
        if appState.config.database[sub] != nil {
            vm.selectSubject(sub, in: appState.config.database)
            if let doc = router.pendingDoctor {
                vm.selectDoctor(doc)
            }
            if let sec = router.pendingSection {
                vm.pushFolder(sec)
            }
        }
        router.pendingSubject = nil
        router.pendingDoctor = nil
        router.pendingSection = nil
    }

    // MARK: - Top Header
    private var topHeaderBar: some View {
        HStack(spacing: 10) {
            Image("HeaderLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 38, height: 38)

            VStack(alignment: .leading, spacing: 2) {
                Text(appState.config.botName.isEmpty ? appState.scope.displayBotName : appState.config.botName)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    OnlineStatusPill()
                    if appState.isSyncing {
                        ProgressView().scaleEffect(0.6)
                    }
                }
            }

            Spacer()

            Button {
                router.showNewFilesSheet = true
            } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "bell.badge.fill")
                        .font(.title3)
                        .foregroundStyle(theme.accent)
                        .padding(8)
                        .background(theme.surface)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(theme.border))
                }
            }

            Button {
                appState.showScopeSelector = true
            } label: {
                Image(systemName: "graduationcap.fill")
                    .font(.subheadline)
                    .foregroundStyle(theme.textPrimary)
                    .padding(9)
                    .background(theme.surface)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(theme.border))
            }

            Button {
                appState.showAuthSheet = true
            } label: {
                UserAvatarView(
                    photoDataURL: appState.user?.photo ?? "",
                    gender: appState.user?.gender ?? "",
                    size: 36
                )
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(theme.surface)
        .overlay(Divider(), alignment: .bottom)
    }

    // MARK: - Search Bar
    private var searchBarSection: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(theme.textSecondary)
                TextField(appState.t("search_placeholder"), text: $vm.searchQuery)
                    .textFieldStyle(.plain)
                    .foregroundStyle(theme.textPrimary)
                    .autocorrectionDisabled()
                if !vm.searchQuery.isEmpty {
                    Button {
                        vm.searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(theme.textSecondary)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(theme.surfaceElevated)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(theme.border))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)

            let hits = vm.searchFiles(in: appState.config.database)
            if vm.searchQuery.trimmingCharacters(in: .whitespaces).count >= 2 {
                if hits.isEmpty {
                    Text(appState.language == .arabic ? "لا توجد ملفات مطابقة" : "No files found")
                        .font(.caption)
                        .foregroundStyle(theme.textSecondary)
                        .padding(.bottom, 8)
                } else {
                    ScrollView {
                        VStack(spacing: 6) {
                            ForEach(hits.prefix(25)) { hit in
                                Button {
                                    vm.searchQuery = ""
                                    handleItemTap(CourseItem(id: hit.id, name: hit.name, type: hit.type, link: hit.link, ts: hit.ts))
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: vm.fileIconName(for: hit.name))
                                            .foregroundStyle(theme.accent)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(hit.name)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(theme.textPrimary)
                                                .lineLimit(1)
                                            Text(hit.path.joined(separator: " › "))
                                                .font(.caption2)
                                                .foregroundStyle(theme.textSecondary)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                    }
                                    .padding(10)
                                    .background(theme.surface)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.bottom, 8)
                    }
                    .frame(maxHeight: 220)
                }
            }
        }
    }

    // MARK: - Broadcast Banner
    private var broadcastBanner: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: "megaphone.fill")
                    .foregroundStyle(.yellow)
                Text(appState.config.generalBroadcast.title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(theme.textPrimary)
                Spacer()
            }
            Text(appState.config.generalBroadcast.body)
                .font(.caption)
                .foregroundStyle(theme.textSecondary)
        }
        .padding(12)
        .background(Color.yellow.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.yellow.opacity(0.3)))
        .padding(.top, 4)
    }

    // MARK: - Subjects Strip
    private func subjectsStrip(subjects: [String]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(subjects, id: \.self) { sub in
                    let selected = vm.selectedSubject == sub
                    Button {
                        vm.selectSubject(sub, in: appState.config.database)
                    } label: {
                        Text(sub)
                            .font(.subheadline.weight(.bold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(selected ? theme.accent : theme.surface)
                            .foregroundStyle(selected ? .white : theme.textPrimary)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(selected ? theme.accent : theme.border))
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: - Doctors & Sections Two-Column Split
    private var doctorsAndSectionsGrid: some View {
        let doctors = vm.selectedSubject.flatMap { appState.config.database[$0]?.doctors } ?? []
        let currentItems = vm.currentItems(in: appState.config.database)
        let folders = currentItems.filter { $0.isFolder }

        return HStack(alignment: .top, spacing: 10) {
            // Doctors Column
            VStack(alignment: .leading, spacing: 8) {
                Text(appState.t("home_doctors"))
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(theme.accent)

                if doctors.isEmpty {
                    Text(appState.t("home_no_doctors"))
                        .font(.caption)
                        .foregroundStyle(theme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 20)
                } else {
                    ScrollView {
                        VStack(spacing: 6) {
                            ForEach(doctors, id: \.self) { doc in
                                let active = vm.selectedDoctor == doc
                                Button {
                                    vm.selectDoctor(doc)
                                } label: {
                                    Text(doc)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(active ? .white : theme.textPrimary)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 9)
                                        .background(active ? theme.accent : theme.surfaceElevated)
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                            }
                        }
                    }
                    .frame(maxHeight: 190)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity)
            .background(theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(theme.border))

            // Sections Column
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(vm.folderStack.last?.replacingOccurrences(of: "🔔", with: "").trimmingCharacters(in: .whitespaces) ?? appState.t("home_sections"))
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(theme.accent)
                        .lineLimit(1)
                    Spacer()
                    if !vm.folderStack.isEmpty {
                        Button(appState.t("home_back")) {
                            vm.popFolder()
                        }
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(theme.accent.opacity(0.15))
                        .clipShape(Capsule())
                    }
                }

                if vm.selectedDoctor == nil {
                    Text(appState.t("home_choose_doc"))
                        .font(.caption)
                        .foregroundStyle(theme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 20)
                } else if folders.isEmpty {
                    Text(appState.t("home_no_sections"))
                        .font(.caption)
                        .foregroundStyle(theme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 20)
                } else {
                    ScrollView {
                        VStack(spacing: 6) {
                            ForEach(folders) { folder in
                                Button {
                                    vm.pushFolder(folder.name)
                                } label: {
                                    HStack {
                                        Text(folder.name)
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(theme.textPrimary)
                                            .lineLimit(1)
                                        Spacer()
                                        Text("\(folder.children?.count ?? 0)")
                                            .font(.caption2)
                                            .foregroundStyle(theme.textSecondary)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 9)
                                    .background(theme.surfaceElevated)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                            }
                        }
                    }
                    .frame(maxHeight: 190)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity)
            .background(theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(theme.border))
        }
    }

    // MARK: - Files List
    private var filesListSection: some View {
        let currentItems = vm.currentItems(in: appState.config.database)
        let files = currentItems.filter { !$0.isFolder }

        return VStack(spacing: 8) {
            if files.isEmpty {
                OrvixEmptyState(
                    systemImage: "doc.text.magnifyingglass",
                    title: appState.t("home_no_files"),
                    subtitle: "",
                    theme: theme
                )
                .background(theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 16))
            } else {
                ForEach(files) { file in
                    fileRow(file)
                }
            }
        }
    }

    private func fileRow(_ file: CourseItem) -> some View {
        let cached = !file.isNotification && offlineManager.isCached(url: file.link, name: file.name)
        let isFav = appState.isFavorite(id: file.id)

        return HStack(spacing: 12) {
            Image(systemName: file.isNotification ? "bell.fill" : vm.fileIconName(for: file.name))
                .font(.title3)
                .foregroundStyle(file.isNotification ? .orange : theme.accent)
                .frame(width: 34, height: 34)
                .background((file.isNotification ? Color.orange : theme.accent).opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 9))

            VStack(alignment: .leading, spacing: 3) {
                Text(file.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(2)

                HStack(spacing: 6) {
                    Circle()
                        .fill(file.isNotification ? .orange : (cached ? .green : theme.textSecondary.opacity(0.5)))
                        .frame(width: 6, height: 6)
                    Text(file.isNotification ? appState.t("home_badge_notif") : (cached ? appState.t("home_badge_offline") : appState.t("home_badge_online")))
                        .font(.caption2)
                        .foregroundStyle(cached ? .green : theme.textSecondary)
                }
            }

            Spacer()

            if !file.isNotification, let link = file.link, link != "#" {
                Button {
                    appState.toggleFavorite(item: file)
                } label: {
                    Image(systemName: isFav ? "star.fill" : "star")
                        .foregroundStyle(isFav ? .yellow : theme.textSecondary)
                        .padding(6)
                }
            }
        }
        .padding(12)
        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(theme.border))
        .contentShape(Rectangle())
        .onTapGesture {
            handleItemTap(file)
        }
        .contextMenu {
            if !file.isNotification, let link = file.link, link != "#" {
                Button {
                    Task { await shareFile(file) }
                } label: {
                    Label(appState.t("share"), systemImage: "square.and.arrow.up")
                }
                Button {
                    appState.toggleFavorite(item: file)
                } label: {
                    Label(isFav ? "Remove Favorite" : "Add to Favorites", systemImage: isFav ? "star.slash" : "star")
                }
            }
        }
    }

    private func handleItemTap(_ item: CourseItem) {
        HapticService.impact(.light)
        if item.isNotification {
            noticeAlertItem = item
        } else {
            viewerItem = item
        }
    }

    private func shareFile(_ item: CourseItem) async {
        guard let link = item.link else { return }
        if let record = try? await offlineManager.downloadFile(urlString: link, fileName: item.name, type: item.type) {
            shareFileURL = offlineManager.localFileURL(for: record)
            showShareSheet = true
        }
    }
}
