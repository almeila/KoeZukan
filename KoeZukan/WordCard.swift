import Foundation
import SwiftData

/// 写真1枚と声1つの組み合わせ。写真と声の本体はファイルに保存し、ここではファイル名だけを持つ。
@Model
final class WordCard {
    var name: String
    var photoFile: String
    var voiceFile: String
    var createdAt: Date

    init(name: String, photoFile: String, voiceFile: String) {
        self.name = name
        self.photoFile = photoFile
        self.voiceFile = voiceFile
        self.createdAt = Date()
    }
}
