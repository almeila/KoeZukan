#if DEBUG
import SwiftData
import SwiftUI
import UIKit

/// Xcodeのプレビュー用。見本の絵を4枚入れる（声は入っていない）。
@MainActor
private enum PreviewData {
    static let container: ModelContainer = {
        let container = try! ModelContainer(
            for: WordCard.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let samples: [(String, String, UIColor)] = [
            ("くるま", "car.fill", .systemBlue),
            ("いぬ", "dog.fill", .systemOrange),
            ("さかな", "fish.fill", .systemTeal),
            ("くまさん", "teddybear.fill", .systemPink),
        ]
        for (name, symbol, color) in samples {
            let file = (try? MediaStore.savePhoto(picture(symbol, color))) ?? ""
            container.mainContext.insert(
                WordCard(name: name, photoFile: file, voiceFile: "preview-no-voice.m4a")
            )
        }
        return container
    }()

    private static func picture(_ symbol: String, _ color: UIColor) -> UIImage {
        let size = CGSize(width: 600, height: 600)
        return UIGraphicsImageRenderer(size: size).image { context in
            color.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            let configuration = UIImage.SymbolConfiguration(pointSize: 240)
            guard let icon = UIImage(systemName: symbol, withConfiguration: configuration)?
                .withTintColor(.white, renderingMode: .alwaysOriginal) else { return }
            icon.draw(at: CGPoint(
                x: (size.width - icon.size.width) / 2,
                y: (size.height - icon.size.height) / 2
            ))
        }
    }
}

#Preview("こどもモード") {
    KidsView()
        .environment(AudioService())
        .modelContainer(PreviewData.container)
}

#Preview("おやモード") {
    ParentView()
        .environment(AudioService())
        .modelContainer(PreviewData.container)
}

#Preview("登録") {
    EditCardView(card: nil)
        .environment(AudioService())
        .modelContainer(PreviewData.container)
}
#endif
