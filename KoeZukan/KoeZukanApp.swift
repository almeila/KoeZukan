import SwiftData
import SwiftUI

@main
struct KoeZukanApp: App {
    @State private var audio = AudioService()

    var body: some Scene {
        WindowGroup {
            KidsView()
                .environment(audio)
        }
        .modelContainer(for: WordCard.self)
    }
}
