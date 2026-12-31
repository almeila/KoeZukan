import AVFoundation
import Observation

/// 録音と再生。プレーヤーは1つだけなので、声が重なることはない。
@MainActor
@Observable
final class AudioService: NSObject {
    static let maxRecordingSeconds: TimeInterval = 10

    /// 再生中の声。止まっていれば nil。
    private(set) var playingURL: URL?
    var isPlaying: Bool { playingURL != nil }
    private(set) var isRecording = false
    /// 録音を始める準備中。まだ声は録れていない。
    private(set) var isPreparingToRecord = false

    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var onRecorded: ((Bool) -> Void)?
    /// 準備を待つ間に止められたり、別の声に変わったりしたことを見分ける番号。
    @ObservationIgnored private var playRequest = 0
    @ObservationIgnored private var recordRequest = 0

    // MARK: 音の設定

    private nonisolated static let sessionQueue = DispatchQueue(label: "KoeZukan.AudioSession")

    /// 録音用と再生用の切り替えには数秒かかることがあるので、画面を止めないように別のキューで行う。
    private nonisolated static func activate(
        _ category: AVAudioSession.Category, options: AVAudioSession.CategoryOptions = []
    ) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            sessionQueue.async {
                continuation.resume(with: Result {
                    let session = AVAudioSession.sharedInstance()
                    try session.setCategory(category, mode: .default, options: options)
                    try session.setActive(true)
                })
            }
        }
    }

    /// 録音のあと、次の再生がすぐ始まるように、先に再生用へ戻しておく。
    func preparePlayback() {
        Task { try? await Self.activate(.playback) }
    }

    // MARK: 再生

    /// 再生を始め、声の長さ（秒）を返す。range を渡すと、その範囲だけを流す。再生できなければ nil。
    @discardableResult
    func play(_ url: URL, range: ClosedRange<TimeInterval>? = nil) async -> TimeInterval? {
        stopPlaying()
        let request = playRequest
        playingURL = url
        do {
            // .playback なので、消音モードでも声が出る。
            try await Self.activate(.playback)
            guard request == playRequest else { return nil }

            let player = try AVAudioPlayer(contentsOf: url)
            player.delegate = self
            if let range { player.currentTime = range.lowerBound }
            guard player.play() else {
                stopPlaying()
                return nil
            }
            self.player = player
            guard let range else { return player.duration }
            let length = range.upperBound - range.lowerBound
            Task {
                try? await Task.sleep(for: .seconds(length))
                if request == playRequest { stopPlaying() }
            }
            return length
        } catch {
            if request == playRequest { stopPlaying() }
            return nil
        }
    }

    /// 確認用の再生ボタン。その声が再生中なら止め、そうでなければ流す。
    func togglePlaying(_ url: URL, range: ClosedRange<TimeInterval>? = nil) {
        if playingURL == url {
            stopPlaying()
        } else {
            Task { await play(url, range: range) }
        }
    }

    func stopPlaying() {
        playRequest += 1
        player?.stop()
        player = nil
        playingURL = nil
    }

    // MARK: 録音

    func startRecording(to url: URL, completion: @escaping (Bool) -> Void) async {
        guard !isRecording, !isPreparingToRecord else { return }
        stopPlaying()
        recordRequest += 1
        let request = recordRequest
        isPreparingToRecord = true
        do {
            try await Self.activate(.playAndRecord, options: [.defaultToSpeaker])
            guard request == recordRequest else { return }
            isPreparingToRecord = false

            let recorder = try AVAudioRecorder(url: url, settings: [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
            ])
            recorder.delegate = self
            guard recorder.record(forDuration: Self.maxRecordingSeconds) else {
                completion(false)
                return
            }
            self.recorder = recorder
            onRecorded = completion
            isRecording = true
        } catch {
            guard request == recordRequest else { return }
            isPreparingToRecord = false
            completion(false)
        }
    }

    /// 録音を止める。結果は startRecording の completion に届く。
    func stopRecording() {
        recorder?.stop()
    }

    func cancelRecording() {
        recordRequest += 1
        isPreparingToRecord = false
        onRecorded = nil
        recorder?.stop()
        recorder = nil
        isRecording = false
    }
}

extension AudioService: AVAudioPlayerDelegate, AVAudioRecorderDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let finished = ObjectIdentifier(player)
        Task { @MainActor in
            guard let current = self.player, ObjectIdentifier(current) == finished else { return }
            self.stopPlaying()
        }
    }

    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        let finished = ObjectIdentifier(recorder)
        Task { @MainActor in
            guard let current = self.recorder, ObjectIdentifier(current) == finished else { return }
            self.recorder = nil
            self.isRecording = false
            let completion = self.onRecorded
            self.onRecorded = nil
            completion?(flag)
        }
    }
}
