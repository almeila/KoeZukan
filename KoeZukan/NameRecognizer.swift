import Foundation
import Speech

/// 録音した声から名前を推定する。端末内で認識できる場合だけ動き、声を外部に送らない。
enum NameRecognizer {
    static func recognize(_ url: URL) async -> String? {
        guard await requestAuthorization() == .authorized,
              let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ja-JP")),
              recognizer.isAvailable,
              recognizer.supportsOnDeviceRecognition
        else { return nil }

        let request = SFSpeechURLRecognitionRequest(url: url)
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = false

        let text: String? = await withCheckedContinuation { continuation in
            let once = ResumeOnce(continuation)
            recognizer.recognitionTask(with: request) { result, error in
                if let result, result.isFinal {
                    once.resume(result.bestTranscription.formattedString)
                } else if error != nil {
                    once.resume(nil)
                }
            }
        }
        guard let text, !text.isEmpty else { return nil }
        return hiragana(text)
    }

    private static func requestAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
    }

    /// 「お母さん」が「おははさん」になるのを防ぐ、家族の呼び名の読み。
    /// 「祖父」は「父」を含むので、長いものを先に置く。
    private static let familyReadings: [(kanji: String, kana: String)] = [
        ("祖父", "じい"), ("祖母", "ばあ"), ("[伯叔]父", "おじ"), ("[伯叔]母", "おば"),
        ("父", "とう"), ("母", "かあ"), ("兄", "にい"), ("姉", "ねえ"),
    ]

    /// 漢字を含むときだけ、ひらがなに直す（車 → くるま）。カタカナはそのまま残す。
    static func hiragana(_ original: String) -> String {
        let text = familyReadings.reduce(original) { result, reading in
            result.replacingOccurrences(
                of: reading.kanji + "(?=さん|ちゃん|さま|様)", with: reading.kana, options: .regularExpression
            )
        }
        guard text.range(of: "\\p{Han}", options: .regularExpression) != nil else { return text }

        let source = text as CFString
        let tokenizer = CFStringTokenizerCreate(
            nil, source, CFRangeMake(0, CFStringGetLength(source)),
            kCFStringTokenizerUnitWordBoundary, Locale(identifier: "ja_JP") as CFLocale
        )
        var output = ""
        while !CFStringTokenizerAdvanceToNextToken(tokenizer).isEmpty {
            let range = CFStringTokenizerGetCurrentTokenRange(tokenizer)
            let token = (text as NSString).substring(
                with: NSRange(location: range.location, length: range.length)
            )
            let hasKanji = token.range(of: "\\p{Han}", options: .regularExpression) != nil
            if hasKanji,
               let latin = CFStringTokenizerCopyCurrentTokenAttribute(
                   tokenizer, kCFStringTokenizerAttributeLatinTranscription
               ) as? String,
               let kana = latin.applyingTransform(.latinToHiragana, reverse: false) {
                output += kana
            } else {
                output += token
            }
        }
        return output.isEmpty ? text : output
    }
}

/// 認識の結果が複数回届いても、continuation を1回だけ再開する。
private final class ResumeOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<String?, Never>?

    init(_ continuation: CheckedContinuation<String?, Never>) {
        self.continuation = continuation
    }

    func resume(_ value: String?) {
        lock.lock()
        let pending = continuation
        continuation = nil
        lock.unlock()
        pending?.resume(returning: value)
    }
}
