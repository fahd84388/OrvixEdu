import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct AdminDataTabView: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var vm: AdminViewModel

    @State private var newSubjectName = ""
    @State private var newDoctorName = ""
    @State private var newFolderName = ""
    @State private var keepOriginalName = true
    @State private var customFileName = ""
    @State private var showFileImporter = false
    @State private var showPhotoPicker = false
    @State private var pickedPhoto: PhotosPickerItem?

    private var theme: AppTheme {
        AppTheme(isDark: appState.isDarkMode, accent: Color(hex: appState.accentHex))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                if !vm.teacherScopes.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(vm.teacherScopes, id: \.scopeKey) { sc in
                                Button(sc.displayName) {
                                    let parts = sc.scopeKey.components(separatedBy: "__")
                                    if parts.count >= 3 {
                                        appState.applyScope(AcademicScope(department: parts[0], year: parts[1], term: parts[2]))
                                    }
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                }

                // Subjects Strip
                let allSubs = appState.config.database.keys.sorted()
                let allowed = appState.allowedAdminSubjects
                let visibleSubs = allowed.map { allow in allSubs.filter { allow.contains($0) } } ?? allSubs

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(visibleSubs, id: \.self) { sub in
                            Button {
                                vm.selectedSubject = sub
                                vm.selectedDoctor = appState.config.database[sub]?.doctors.first ?? ""
                                vm.folderStack = []
                            } label: {
                                Text(sub)
                                    .font(.caption.weight(.bold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(vm.selectedSubject == sub ? theme.accent : theme.surface)
                                    .foregroundStyle(vm.selectedSubject == sub ? .white : theme.textPrimary)
                                    .clipShape(Capsule())
                            }
                            .contextMenu {
                                if allowed == nil {
                                    Button("Delete Subject", role: .destructive) {
                                        Task { await vm.deleteSubject(sub, appState: appState) }
                                    }
                                }
                            }
                        }
                    }
                }

                if allowed == nil {
                    HStack {
                        TextField("New subject name...", text: $newSubjectName)
                            .inputStyle(theme: theme)
                        Button("+ Subject") {
                            let s = newSubjectName
                            newSubjectName = ""
                            Task { await vm.createSubject(name: s, appState: appState) }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }

                // Doctors & Folders Split
                let doctors = appState.config.database[vm.selectedSubject]?.doctors ?? []
                let items = vm.currentFolderItems(in: appState.config.database)
                let folders = items.filter { $0.isFolder }
                let files = items.filter { !$0.isFolder }

                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Doctors").font(.caption.weight(.heavy)).foregroundStyle(theme.accent)
                        ForEach(doctors, id: \.self) { doc in
                            Text(doc)
                                .font(.caption.weight(.semibold))
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(vm.selectedDoctor == doc ? theme.accent : theme.surfaceElevated)
                                .foregroundStyle(vm.selectedDoctor == doc ? .white : theme.textPrimary)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .onTapGesture {
                                    vm.selectedDoctor = doc
                                    vm.folderStack = []
                                }
                                .contextMenu {
                                    Button("Delete Doctor", role: .destructive) {
                                        Task { await vm.deleteDoctor(doc, appState: appState) }
                                    }
                                }
                        }
                        HStack {
                            TextField("Add doctor", text: $newDoctorName).inputStyle(theme: theme)
                            Button("+") {
                                let d = newDoctorName; newDoctorName = ""
                                Task { await vm.createDoctor(name: d, appState: appState) }
                            }.buttonStyle(.bordered)
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity)
                    .background(theme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 14))

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(vm.folderStack.last ?? "Folders").font(.caption.weight(.heavy)).foregroundStyle(theme.accent)
                            Spacer()
                            if !vm.folderStack.isEmpty {
                                Button("Back") { vm.folderStack.removeLast() }.font(.caption2)
                            }
                        }
                        ForEach(folders) { folder in
                            Text("📂 \(folder.name)")
                                .font(.caption.weight(.semibold))
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(theme.surfaceElevated)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .onTapGesture { vm.folderStack.append(folder.name) }
                                .contextMenu {
                                    Button("Delete Folder", role: .destructive) {
                                        Task { await vm.deleteCourseItem(folder, appState: appState) }
                                    }
                                }
                        }
                        HStack {
                            TextField("Add folder", text: $newFolderName).inputStyle(theme: theme)
                            Button("+") {
                                let f = newFolderName; newFolderName = ""
                                Task { await vm.createFolder(name: f, appState: appState) }
                            }.buttonStyle(.bordered)
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity)
                    .background(theme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }

                // Upload Card
                VStack(alignment: .leading, spacing: 10) {
                    Text("Upload File").font(.subheadline.weight(.bold)).foregroundStyle(theme.textPrimary)
                    Text("Target: \(([vm.selectedSubject, vm.selectedDoctor] + vm.folderStack).filter { !$0.isEmpty }.joined(separator: " › "))")
                        .font(.caption)
                        .foregroundStyle(theme.textSecondary)

                    Toggle("Keep original filename", isOn: $keepOriginalName)
                    if !keepOriginalName {
                        TextField("Custom file name...", text: $customFileName).inputStyle(theme: theme)
                    }

                    HStack(spacing: 10) {
                        Button {
                            showFileImporter = true
                        } label: {
                            Label("Choose Document", systemImage: "doc.badge.plus")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(vm.isBusy || vm.selectedDoctor.isEmpty)

                        Button {
                            showPhotoPicker = true
                        } label: {
                            Label("Photo / Video", systemImage: "photo.badge.plus")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .disabled(vm.isBusy || vm.selectedDoctor.isEmpty)
                    }
                }
                .padding(14)
                .background(theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 14))

                // Files in Folder
                VStack(alignment: .leading, spacing: 8) {
                    Text("Files in Selected Folder").font(.subheadline.weight(.bold))
                    if files.isEmpty {
                        Text("No files in this folder.").font(.caption).foregroundStyle(theme.textSecondary)
                    } else {
                        ForEach(files) { file in
                            HStack {
                                Text(file.name).font(.caption.weight(.semibold)).lineLimit(1)
                                Spacer()
                                Button(role: .destructive) {
                                    Task { await vm.deleteCourseItem(file, appState: appState) }
                                } label: {
                                    Image(systemName: "trash")
                                }
                            }
                            .padding(10)
                            .background(theme.surfaceElevated)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }
                .padding(14)
                .background(theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .padding(14)
        }
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.item]) { result in
            if case .success(let url) = result {
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url) {
                    let name = keepOriginalName ? url.lastPathComponent : (customFileName.isEmpty ? url.lastPathComponent : customFileName)
                    Task { await vm.uploadFile(data: data, fileName: name, mimeType: "application/octet-stream", appState: appState) }
                }
            }
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $pickedPhoto, matching: .any(of: [.images, .videos]))
        .onChange(of: pickedPhoto) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    let isVid = item.supportedContentTypes.contains(where: { $0.conforms(to: .movie) })
                    let defaultName = "upload_\(Int(Date().timeIntervalSince1970)).\(isVid ? "mp4" : "jpg")"
                    let name = keepOriginalName ? defaultName : (customFileName.isEmpty ? defaultName : customFileName)
                    await vm.uploadFile(data: data, fileName: name, mimeType: isVid ? "video/mp4" : "image/jpeg", appState: appState)
                }
            }
        }
    }
}
