import ImageIO
import UIKit

/// 写真と声のファイルを端末内に保存する。
enum MediaStore {
    private static let cache = NSCache<NSString, UIImage>()

    private static func folder() throws -> URL {
        let base = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask,
            appropriateFor: nil, create: true
        )
        let folder = base.appendingPathComponent("Cards", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    static func url(for file: String) -> URL? {
        try? folder().appendingPathComponent(file)
    }

    static func savePhoto(_ image: UIImage) throws -> String {
        guard let data = image.jpegData(compressionQuality: 0.85) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let file = UUID().uuidString + ".jpg"
        try data.write(to: folder().appendingPathComponent(file), options: .atomic)
        return file
    }

    static func saveVoice(from source: URL) throws -> String {
        let file = UUID().uuidString + ".m4a"
        try FileManager.default.copyItem(at: source, to: folder().appendingPathComponent(file))
        return file
    }

    static func image(for file: String) -> UIImage? {
        if let cached = cache.object(forKey: file as NSString) { return cached }
        guard let path = url(for: file)?.path, let image = UIImage(contentsOfFile: path) else {
            return nil
        }
        cache.setObject(image, forKey: file as NSString)
        return image
    }

    static func delete(_ file: String) {
        cache.removeObject(forKey: file as NSString)
        if let url = url(for: file) { try? FileManager.default.removeItem(at: url) }
    }

    /// 大きな写真を縮小して読み込む。向きの情報も反映する。
    static func downsample(_ data: Data, maxPixel: Int = 1600) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: image)
    }
}
