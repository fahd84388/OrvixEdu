import Foundation
import Combine
import AVFoundation

@MainActor
final class VoiceNotesViewModel: NSObject, ObservableObject {
    @Published var recordings: [VoiceNoteRecord] = []
    @Published var titleInput: String = ""
    @Published var isRecording: Bool = false
    @Published var elapsedSeconds: Int = 0
    @Published var hasUnsavedRecording: Bool = false
    @Published var playingId: Double?
    @Published var busyRecordId: Double?
    @Published var errorMessage: String?

    private var recorder: AVAudioRecorder?
    private var player: AVAudioPlayer?
    private var recordTimer: Timer?
    private var tempFileName: String?
    private var storageKey: String = "vn_recordings__default"

    private var audioDirectoryURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("VoiceNotes", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    func configure(scopeKey: String) {
        storageKey = "vn_recordings__\(scopeKey)"
        loadRecordings()
    }

    func loadRecordings() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([VoiceNoteRecord].self, from: data) else {
            recordings = []
            return
        }
        recordings = decoded
    }

    private func saveRecordings() {
        if let data = try? JSONEncoder().encode(recordings) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    func toggleRecording() async {
        if isRecording {
            stopRecording()
        } else {
            await startRecording()
        }
    }

    private func startRecording() async {
        let granted: Bool = await withCheckedContinuation { cont in
            AVAudioApplication.requestRecordPermission { ok in
                cont.resume(returning: ok)
            }
        }
        guard granted else {
            errorMessage = "Microphone permission is required."
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)

            let fileName = "vn_\(Int(Date().timeIntervalSince1970)).m4a"
            let url = audioDirectoryURL.appendingPathComponent(fileName)
            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 44100,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
            ]
            recorder = try AVAudioRecorder(url: url, settings: settings)
            recorder?.record()
            tempFileName = fileName
            isRecording = true
            hasUnsavedRecording = false
            elapsedSeconds = 0
            HapticService.impact(.medium)

            recordTimer?.invalidate()
            recordTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    self?.elapsedSeconds += 1
                }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func stopRecording() {
        recorder?.stop()
        recorder = nil
        recordTimer?.invalidate()
        recordTimer = nil
        isRecording = false
        hasUnsavedRecording = tempFileName != nil
        HapticService.impact(.light)
    }

    func saveCurrentRecording() {
        let name = titleInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            errorMessage = "Please enter a recording title first."
            return
        }
        guard let fileName = tempFileName else { return }
        let fmt = DateFormatter()
        fmt.dateFormat = "dd/MM/yyyy"
        let rec = VoiceNoteRecord(
            id: Date().timeIntervalSince1970 * 1000,
            name: name,
            date: fmt.string(from: Date()),
            durationSeconds: elapsedSeconds,
            audioFileName: fileName
        )
        recordings.insert(rec, at: 0)
        saveRecordings()
        titleInput = ""
        elapsedSeconds = 0
        tempFileName = nil
        hasUnsavedRecording = false
        HapticService.notify(.success)
    }

    func togglePlay(_ rec: VoiceNoteRecord) {
        if playingId == rec.id {
            player?.stop()
            playingId = nil
            return
        }
        let url = audioDirectoryURL.appendingPathComponent(rec.audioFileName)
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            player = try AVAudioPlayer(contentsOf: url)
            player?.delegate = self
            player?.play()
            playingId = rec.id
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func transcribe(_ rec: VoiceNoteRecord) async {
        let url = audioDirectoryURL.appendingPathComponent(rec.audioFileName)
        guard let data = try? Data(contentsOf: url) else { return }
        busyRecordId = rec.id
        defer { busyRecordId = nil }
        do {
            let text = try await WorkerAPIService.shared.transcribeAudio(fileData: data, fileName: rec.audioFileName, mimeType: "audio/m4a")
            if let idx = recordings.firstIndex(where: { $0.id == rec.id }) {
                recordings[idx].transcript = text
                saveRecordings()
            }
            HapticService.notify(.success)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func summarize(_ rec: VoiceNoteRecord) async {
        guard let transcript = rec.transcript, !transcript.isEmpty else {
            errorMessage = "Please transcribe the audio first."
            return
        }
        busyRecordId = rec.id
        defer { busyRecordId = nil }
        do {
            let summary = try await WorkerAPIService.shared.summarizeTranscript(transcript)
            if let idx = recordings.firstIndex(where: { $0.id == rec.id }) {
                recordings[idx].summary = summary
                saveRecordings()
            }
            HapticService.notify(.success)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func delete(_ rec: VoiceNoteRecord) {
        if playingId == rec.id {
            player?.stop()
            playingId = nil
        }
        try? FileManager.default.removeItem(at: audioDirectoryURL.appendingPathComponent(rec.audioFileName))
        recordings.removeAll { $0.id == rec.id }
        saveRecordings()
    }

    func audioFileURL(for rec: VoiceNoteRecord) -> URL {
        audioDirectoryURL.appendingPathComponent(rec.audioFileName)
    }
}

extension VoiceNotesViewModel: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.playingId = nil
        }
    }
}
