import Foundation
import Combine

@MainActor
final class OfflineStorageManager: ObservableObject {
    static let shared = OfflineStorageManager()

    @Published private(set) var records: [OfflineFileRecord] = []
    @Published private(set) var activeDownloadIDs: Set<String> = []
    @Published private(set) var isBackgroundSyncing: Bool = false

    private let fileManager = FileManager.default
    private let registryFileName = "orvix_offline_registry.json"

    private var offlineDirectoryURL: URL {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("OrvixOffline", isDirectory: true)
        if !fileManager.fileExists(atPath: dir.path) {
            try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private var registryURL: URL {
        offlineDirectoryURL.appendingPathComponent(registryFileName)
    }

    private init() {
        loadRegistry()
    }

    // MARK: - Registry
    func loadRegistry() {
        guard let data = try? Data(contentsOf: registryURL),
              let decoded = try? JSONDecoder().decode([OfflineFileRecord].self, from: data) else {
            records = []
            return
        }
        records = decoded.filter { rec in
            let url = offlineDirectoryURL.appendingPathComponent(rec.localRelativePath)
            return fileManager.fileExists(atPath: url.path)
        }
        saveRegistry()
    }

    private func saveRegistry() {
        guard let data = try? JSONEncoder().encode(records) else { return }
        try? data.write(to: registryURL, options: .atomic)
    }

    var totalBytes: Int64 {
        records.reduce(0) { $0 + $1.sizeBytes }
    }

    var formattedTotalSizeMB: String {
        let mb = Double(totalBytes) / (1024.0 * 1024.0)
        return String(format: "%.2f MB", mb)
    }

    // MARK: - Drive URL Resolution (matches web app)
    func cleanFileName(_ name: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "._-"))
        let scalars = name.unicodeScalars.map { scalar -> String in
            if allowed.contains(scalar) || (scalar.value >= 0x0600 && scalar.value <= 0x06FF) {
                return String(scalar)
            }
            return "_"
        }
        let joined = scalars.joined()
        return joined.isEmpty ? "file" : joined
    }

    func extractDriveId(from url: String?) -> String? {
        guard let url, !url.isEmpty else { return nil }
        let patterns = [
            "/file/d/([a-zA-Z0-9_-]+)",
            "id=([a-zA-Z0-9_-]+)",
            "/d/([a-zA-Z0-9_-]+)"
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern),
               let match = regex.firstMatch(in: url, range: NSRange(url.startIndex..., in: url)),
               let range = Range(match.range(at: 1), in: url) {
                return String(url[range])
            }
        }
        return nil
    }

    func directDownloadURL(for rawURL: String) -> URL? {
        guard !rawURL.isEmpty else { return nil }
        if let driveId = extractDriveId(from: rawURL) {
            if rawURL.contains("/document/") {
                return URL(string: "https://docs.google.com/document/d/\(driveId)/export?format=pdf")
            }
            if rawURL.contains("/presentation/") {
                return URL(string: "https://docs.google.com/presentation/d/\(driveId)/export/pdf")
            }
            if rawURL.contains("/spreadsheets/") {
                return URL(string: "https://docs.google.com/spreadsheets/d/\(driveId)/export?format=xlsx")
            }
            return URL(string: "https://drive.usercontent.google.com/download?id=\(driveId)&export=download&confirm=t")
        }
        return URL(string: rawURL)
    }

    func isCached(url: String?, name: String) -> Bool {
        localRecord(forURL: url, name: name) != nil
    }

    func localRecord(forURL url: String?, name: String) -> OfflineFileRecord? {
        let driveId = extractDriveId(from: url)
        let clean = cleanFileName(name)
        return records.first { rec in
            if let driveId, rec.driveId == driveId { return true }
            if rec.name == name || rec.diskName == name || cleanFileName(rec.name) == clean {
                return fileManager.fileExists(atPath: localFileURL(for: rec).path)
            }
            return false
        }
    }

    func localFileURL(for record: OfflineFileRecord) -> URL {
        offlineDirectoryURL.appendingPathComponent(record.localRelativePath)
    }

    func localData(for record: OfflineFileRecord) -> Data? {
        try? Data(contentsOf: localFileURL(for: record))
    }

    // MARK: - Download & Cache
    @discardableResult
    func downloadFile(urlString: String, fileName: String, type: String = "file") async throws -> OfflineFileRecord {
        if let existing = localRecord(forURL: urlString, name: fileName) {
            return existing
        }
        guard let dlURL = directDownloadURL(for: urlString) else {
            throw APIError.invalidURL
        }
        let trackingKey = extractDriveId(from: urlString) ?? fileName
        activeDownloadIDs.insert(trackingKey)
        defer { activeDownloadIDs.remove(trackingKey) }

        var data = try await fetchVerifiedFileData(from: dlURL, fileName: fileName)
        if data.isEmpty, let driveId = extractDriveId(from: urlString),
           let fallbackURL = URL(string: "https://drive.google.com/uc?export=download&id=\(driveId)&confirm=t") {
            data = try await fetchVerifiedFileData(from: fallbackURL, fileName: fileName)
        }
        guard !data.isEmpty else {
            throw APIError.serverError("Could not download file (empty or HTML interstitial)")
        }

        let diskName = cleanFileName(fileName)
        let uniqueRelPath = "\(Int(Date().timeIntervalSince1970 * 1000))_\(diskName)"
        let destination = offlineDirectoryURL.appendingPathComponent(uniqueRelPath)
        try data.write(to: destination, options: .atomic)

        let record = OfflineFileRecord(
            id: extractDriveId(from: urlString) ?? uniqueRelPath,
            driveId: extractDriveId(from: urlString),
            url: urlString,
            name: fileName,
            diskName: diskName,
            localRelativePath: uniqueRelPath,
            sizeBytes: Int64(data.count),
            date: Date().timeIntervalSince1970 * 1000,
            type: type
        )

        records.removeAll { $0.name == record.name || $0.diskName == record.diskName }
        records.insert(record, at: 0)
        saveRegistry()
        return record
    }

    private func fetchVerifiedFileData(from url: URL, fileName: String) async throws -> Data {
        var req = URLRequest(url: url)
        req.timeoutInterval = 45
        let (data, response) = try await URLSession.shared.data(for: req)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw APIError.httpError(http.statusCode, "Download failed")
        }
        let lower = fileName.lowercased()
        if !lower.hasSuffix(".html") && !lower.hasSuffix(".htm"), data.count < 200_000 {
            let prefix = String(data: data.prefix(128), encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
            if prefix.hasPrefix("<!doctype") || prefix.hasPrefix("<html") {
                return Data()
            }
        }
        return data
    }

    func deleteRecord(_ record: OfflineFileRecord) {
        let url = localFileURL(for: record)
        try? fileManager.removeItem(at: url)
        records.removeAll { $0.id == record.id && $0.localRelativePath == record.localRelativePath }
        saveRegistry()
    }

    func clearAll() {
        for rec in records {
            try? fileManager.removeItem(at: localFileURL(for: rec))
        }
        records = []
        saveRegistry()
    }

    // MARK: - Background Sync
    func shouldAutoCache(fileName: String, settings: OfflineSettings) -> Bool {
        let n = fileName.lowercased()
        if [".mp4", ".mkv", ".avi", ".mov", ".webm", ".m4v"].contains(where: { n.hasSuffix($0) }) {
            return settings.downloadVideos
        }
        if [".mp3", ".wav", ".ogg", ".m4a", ".aac"].contains(where: { n.hasSuffix($0) }) {
            return settings.downloadAudios
        }
        if [".jpg", ".jpeg", ".png", ".gif", ".webp"].contains(where: { n.hasSuffix($0) }) {
            return settings.downloadImages
        }
        return settings.downloadPdf
    }

    func runBackgroundSync(database: [String: SubjectNode], settings: OfflineSettings) async {
        guard !isBackgroundSyncing else { return }
        guard settings.autoDownload, NetworkMonitor.shared.isConnected else { return }
        if settings.wifiOnly && !NetworkMonitor.shared.isOnWiFi { return }

        isBackgroundSyncing = true
        defer { isBackgroundSyncing = false }

        var queue: [CourseItem] = []
        func walk(_ items: [CourseItem]) {
            for item in items {
                if item.isFolder, let children = item.children {
                    walk(children)
                } else if !item.isNotification, let link = item.link, link != "#", !link.hasPrefix("content:") {
                    if shouldAutoCache(fileName: item.name, settings: settings) {
                        queue.append(item)
                    }
                }
            }
        }

        for (_, subjectNode) in database {
            for doc in subjectNode.doctors {
                if let root = subjectNode.doctorRoots[doc] {
                    walk(root)
                }
            }
        }

        for item in queue {
            if !NetworkMonitor.shared.isConnected || !settings.autoDownload { break }
            if settings.wifiOnly && !NetworkMonitor.shared.isOnWiFi { break }
            if let link = item.link, localRecord(forURL: link, name: item.name) == nil {
                _ = try? await downloadFile(urlString: link, fileName: item.name, type: item.type)
            }
        }
    }
}
