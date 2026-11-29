import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct CommunityChatView: View {
    @EnvironmentObject private var appState: AppState
    @StateObject private var vm = CommunityChatViewModel()

    @State private var showPhotoPicker = false
    @State private var showCamera = false
    @State private var pickedItem: PhotosPickerItem?

    private var theme: AppTheme {
        AppTheme(isDark: appState.isDarkMode, accent: Color(hex: appState.accentHex))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                theme.background.ignoresSafeArea()

                VStack(spacing: 0) {
                    if !vm.isJoined {
                        joinBanner
                    }

                    groupsStrip
                    metaToolbar

                    ScrollViewReader { proxy in
                        ScrollView {
                            if vm.messages.isEmpty {
                                OrvixEmptyState(
                                    systemImage: "bubble.left.and.bubble.right",
                                    title: appState.language == .arabic ? "لا توجد رسائل بعد" : "No messages yet",
                                    subtitle: "",
                                    theme: theme
                                )
                            } else {
                                LazyVStack(spacing: 8) {
                                    ForEach(vm.messages) { msg in
                                        chatBubble(msg)
                                            .id(msg.id)
                                    }
                                }
                                .padding(12)
                            }
                        }
                        .onChange(of: vm.messages.count) { _, _ in
                            if let lastId = vm.messages.last?.id {
                                proxy.scrollTo(lastId, anchor: .bottom)
                            }
                        }
                    }

                    if !vm.statusText.isEmpty {
                        Text(vm.statusText)
                            .font(.caption2)
                            .foregroundStyle(theme.textSecondary)
                            .padding(.vertical, 2)
                    }

                    if !vm.pendingMediaName.isEmpty {
                        HStack {
                            Text("📎 \(vm.pendingMediaName)").font(.caption)
                            Spacer()
                            Button("Remove") {
                                vm.pendingMediaData = nil
                                vm.pendingMediaName = ""
                            }.font(.caption)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        .background(theme.accent.opacity(0.14))
                    }

                    composerBar
                }
            }
            .navigationTitle(appState.t("cc_title"))
            .navigationBarTitleDisplayMode(.inline)
            .photosPicker(isPresented: $showPhotoPicker, selection: $pickedItem, matching: .any(of: [.images, .videos]))
            .onChange(of: pickedItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        let isVid = item.supportedContentTypes.contains(where: { $0.conforms(to: .movie) })
                        vm.pendingMediaData = data
                        vm.pendingIsVideo = isVid
                        vm.pendingMediaMime = isVid ? "video/mp4" : "image/jpeg"
                        vm.pendingMediaName = isVid ? "video.mp4" : "photo.jpg"
                    }
                }
            }
            .sheet(isPresented: $showCamera) {
                CameraCaptureView { image in
                    if let jpeg = image.jpegData(compressionQuality: 0.8) {
                        vm.pendingMediaData = jpeg
                        vm.pendingIsVideo = false
                        vm.pendingMediaMime = "image/jpeg"
                        vm.pendingMediaName = "camera.jpg"
                    }
                }
            }
            .task {
                await vm.onOpen(appState: appState)
            }
            .onChange(of: appState.scope.scopeKey) { _, _ in
                vm.selectedGroupId = "general"
                Task { await vm.onOpen(appState: appState) }
            }
            .onDisappear { vm.onClose() }
        }
    }

    private var joinBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(appState.language == .arabic ? "سجّل مرة واحدة لهذا النطاق للانضمام للمحادثة" : "Enter once per scope to join chat")
                .font(.caption.weight(.semibold))
                .foregroundStyle(theme.accent)
            HStack(spacing: 8) {
                TextField("Name", text: $vm.profileName)
                    .inputStyle(theme: theme)
                TextField("Phone", text: $vm.profilePhone)
                    .keyboardType(.phonePad)
                    .inputStyle(theme: theme)
                Button("Join") {
                    Task { await vm.register(appState: appState) }
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(10)
        .background(theme.surface)
        .overlay(Divider(), alignment: .bottom)
    }

    private var groupsStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(vm.groups) { grp in
                    let active = grp.id == vm.selectedGroupId
                    Button {
                        Task { await vm.selectGroup(grp.id, scopeKey: appState.scope.scopeKey) }
                    } label: {
                        Text(grp.name)
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(active ? theme.accent : theme.surface)
                            .foregroundStyle(active ? .white : theme.textPrimary)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(active ? theme.accent : theme.border))
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .background(theme.surface)
    }

    private var metaToolbar: some View {
        HStack(spacing: 8) {
            Button { vm.togglePin(appState: appState) } label: {
                Label("Pin", systemImage: vm.isPinned(appState: appState) ? "pin.fill" : "pin")
                    .font(.caption2)
            }
            .buttonStyle(.bordered)

            Button { vm.toggleMute(appState: appState) } label: {
                Label("Mute", systemImage: vm.isMuted(appState: appState) ? "bell.slash.fill" : "bell.slash")
                    .font(.caption2)
            }
            .buttonStyle(.bordered)

            if appState.hasAdminAccess {
                Button {
                    Task { await vm.toggleLock(appState: appState) }
                } label: {
                    Label(vm.isLocked ? "Unlock" : "Lock", systemImage: vm.isLocked ? "lock.fill" : "lock.open")
                        .font(.caption2)
                }
                .buttonStyle(.bordered)
            }

            Spacer()
            if vm.membersInScope > 0 {
                Text("👥 \(vm.membersInScope)")
                    .font(.caption2)
                    .foregroundStyle(theme.textSecondary)
            }
            if vm.isLocked {
                Text("🔒").font(.caption2)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(theme.surfaceElevated)
    }

    private func chatBubble(_ msg: ChatMessage) -> some View {
        let isMine = vm.isJoined && msg.sender_phone == vm.profilePhone
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(msg.sender_name ?? "Student")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(theme.accent)
                Spacer()
                if let ts = msg.created_at {
                    Text(Date(timeIntervalSince1970: ts / 1000), style: .time)
                        .font(.caption2)
                        .foregroundStyle(theme.textSecondary)
                }
            }

            if let media = msg.media_url, !media.isEmpty, let url = URL(string: media) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let img):
                        img.resizable().scaledToFit().frame(maxHeight: 220).clipShape(RoundedRectangle(cornerRadius: 10))
                    default:
                        Link(destination: url) {
                            Label("Open Attached Media", systemImage: "play.circle.fill")
                                .font(.caption)
                        }
                    }
                }
            }

            if let txt = msg.message_text, !txt.isEmpty {
                Text(txt)
                    .font(.subheadline)
                    .foregroundStyle(theme.textPrimary)
            }

            HStack(spacing: 8) {
                if let rx = msg.reactions, !rx.isEmpty {
                    ForEach(rx.keys.sorted(), id: \.self) { emoji in
                        Text("\(emoji) \(rx[emoji] ?? 0)")
                            .font(.caption2)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(theme.surfaceElevated)
                            .clipShape(Capsule())
                    }
                }
                Spacer()
                Menu {
                    ForEach(["👍", "❤️", "😂", "🔥"], id: \.self) { em in
                        Button(em) {
                            Task { await vm.react(messageId: msg.id, emoji: em, scopeKey: appState.scope.scopeKey) }
                        }
                    }
                    if isMine || appState.hasAdminAccess {
                        Button("Delete", role: .destructive) {
                            Task { await vm.deleteMessage(id: msg.id, scopeKey: appState.scope.scopeKey) }
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.caption)
                        .foregroundStyle(theme.textSecondary)
                }
            }
        }
        .padding(11)
        .background(isMine ? theme.accent.opacity(0.14) : theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(theme.border))
    }

    private var composerBar: some View {
        HStack(spacing: 8) {
            Menu {
                Button { showPhotoPicker = true } label: { Label("Photo / Video Library", systemImage: "photo.on.rectangle") }
                Button { showCamera = true } label: { Label("Camera", systemImage: "camera") }
            } label: {
                Image(systemName: "paperclip.circle.fill")
                    .font(.title2)
                    .foregroundStyle(theme.accent)
            }

            TextField(appState.t("cc_msg_placeholder"), text: $vm.composerText, axis: .vertical)
                .lineLimit(1...4)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(theme.surfaceElevated)
                .clipShape(RoundedRectangle(cornerRadius: 18))

            Button {
                Task { await vm.sendMessage(scopeKey: appState.scope.scopeKey) }
            } label: {
                if vm.isSending {
                    ProgressView()
                } else {
                    Image(systemName: "paperplane.circle.fill")
                        .font(.title)
                        .foregroundStyle(theme.accent)
                }
            }
            .disabled(vm.isSending || (vm.isLocked && !appState.hasAdminAccess))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(theme.surface)
        .overlay(Divider(), alignment: .top)
    }
}
