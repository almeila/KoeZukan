import Accelerate
import AVFoundation

/// 録音した声と、そのうち使う範囲。前後の無音を自動で見つけ、切り取って書き出す。
struct VoiceClip {
    /// 使う範囲の最短の長さ（秒）。
    static let minimumLength: TimeInterval = 0.3
    private static let secondsPerLevel: TimeInterval = 0.02

    let url: URL
    let duration: TimeInterval
    /// 0.02秒ごとの音の大きさ。
    let levels: [Float]
    var range: ClosedRange<TimeInterval>

    /// 読み込めなければ nil。最初は全体を使う範囲にする。
    init?(url: URL) {
        guard let file = try? AVAudioFile(forReading: url), file.length > 0,
              let buffer = AVAudioPCMBuffer(
                  pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)
              ),
              (try? file.read(into: buffer)) != nil,
              let samples = buffer.floatChannelData?[0], buffer.frameLength > 0
        else { return nil }

        let sampleRate = file.processingFormat.sampleRate
        let count = Int(buffer.frameLength)
        let step = max(Int(sampleRate * Self.secondsPerLevel), 1)
        self.url = url
        duration = Double(count) / sampleRate
        levels = stride(from: 0, to: count, by: step).map { start in
            var level: Float = 0
            vDSP_rmsqv(samples + start, 1, &level, vDSP_Length(min(step, count - start)))
            return level
        }
        range = 0...duration
    }

    var length: TimeInterval { range.upperBound - range.lowerBound }
    var isTrimmed: Bool { length < duration - 0.01 }

    /// 前後の無音を除いた範囲にする。声が見つからなければ全体のまま。
    mutating func trimSilence() {
        range = 0...duration
        guard let peak = levels.max(), peak > 0 else { return }
        // まわりの雑音より大きく、一番大きい声の1割弱を超えたところを声とみなす。
        let noise = levels.sorted()[levels.count / 10]
        let threshold = max(peak * 0.08, min(noise * 3, peak * 0.3))

        // ボタンを押した「カチッ」という短い音を声と間違えないよう、0.06秒以上続く音だけを数える。
        var first: Int?
        var last = 0
        var run = 0
        for (index, level) in levels.enumerated() {
            run = level > threshold ? run + 1 : 0
            if run >= 3 {
                if first == nil { first = index - 2 }
                last = index
            }
        }
        guard let first else { return }

        // 言葉の始めと、消えていく終わりが欠けないように少し残す。
        let start = max(Double(first) * Self.secondsPerLevel - 0.1, 0)
        let end = min(Double(last + 1) * Self.secondsPerLevel + 0.25, duration)
        if end - start >= Self.minimumLength { range = start...end }
    }

    /// 使う範囲だけを一時ファイルに書き出す。
    func export() throws -> URL {
        let source = try AVAudioFile(forReading: url)
        let sampleRate = source.processingFormat.sampleRate
        source.framePosition = AVAudioFramePosition(range.lowerBound * sampleRate)
        let frames = AVAudioFrameCount(length * sampleRate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: source.processingFormat, frameCapacity: frames) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try source.read(into: buffer, frameCount: frames)

        let output = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString + ".m4a")
        let file = try AVAudioFile(forWriting: output, settings: [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: source.processingFormat.channelCount,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
        ])
        try file.write(from: buffer)
        return output
    }
}
