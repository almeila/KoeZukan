import SwiftData
import SwiftUI

/// こどもモード。写真を押すと、拡大して親の声を流す。
struct KidsView: View {
    /// 1画面に並べる写真の数。大きく見せたいときは 2 にする。
    private let cardsPerPage = 4

    private struct Showing: Equatable {
        var card: WordCard
        var playCount = 0
    }

    @Environment(AudioService.self) private var audio
    @Query(sort: \WordCard.createdAt) private var cards: [WordCard]
    @State private var showing: Showing?
    @State private var isParentMode = false

    private var pages: [[WordCard]] {
        stride(from: 0, to: cards.count, by: cardsPerPage).map {
            Array(cards[$0..<min($0 + cardsPerPage, cards.count)])
        }
    }

    var body: some View {
        ZStack {
            Color(red: 1.0, green: 0.97, blue: 0.90).ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    ParentLock(open: openParentMode)
                }
                .padding(.horizontal)

                if cards.isEmpty {
                    emptyView
                } else {
                    TabView {
                        ForEach(pages, id: \.first?.persistentModelID) { page in
                            CardGrid(cards: page, tap: show)
                                .padding(.horizontal, 20)
                                .padding(.bottom, 48)
                        }
                    }
                    .tabViewStyle(.page)
                    .indexViewStyle(.page(backgroundDisplayMode: .always))
                }
            }

            if let showing {
                BigCard(card: showing.card, playCount: showing.playCount, replay: replay)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
                    .zIndex(1)
            }
        }
        .preferredColorScheme(.light)
        .task(id: showing) { await playAndClose() }
        .fullScreenCover(isPresented: $isParentMode) { ParentView() }
    }

    private var emptyView: some View {
        VStack(spacing: 20) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 64))
                .foregroundStyle(.orange)
            Text("まだ写真がありません")
                .font(.title2.bold())
            Button("写真と声を登録する", action: openParentMode)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func show(_ card: WordCard) {
        guard showing == nil else { return }
        withAnimation(.spring(duration: 0.4, bounce: 0.35)) { showing = Showing(card: card) }
    }

    /// 声が流れている間は押しても何も起きない。終わっていればもう一度流す。
    private func replay() {
        guard !audio.isPlaying else { return }
        showing?.playCount += 1
    }

    private func openParentMode() {
        showing = nil
        audio.stopPlaying()
        isParentMode = true
    }

    private func playAndClose() async {
        guard let showing else { return }
        var seconds: TimeInterval = 1
        if let url = MediaStore.url(for: showing.card.voiceFile), let duration = await audio.play(url) {
            seconds = duration
        }
        try? await Task.sleep(for: .seconds(seconds + 2))
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.3)) { self.showing = nil }
    }
}

private struct CardGrid: View {
    let cards: [WordCard]
    let tap: (WordCard) -> Void
    private let spacing: CGFloat = 16

    var body: some View {
        GeometryReader { proxy in
            let isWide = proxy.size.width > proxy.size.height
            let columns = cards.count <= 2 ? (isWide ? cards.count : 1) : 2
            let rows = Int(ceil(Double(cards.count) / Double(columns)))
            let width = (proxy.size.width - spacing * CGFloat(columns - 1)) / CGFloat(columns)
            let height = (proxy.size.height - spacing * CGFloat(rows - 1)) / CGFloat(rows)

            LazyVGrid(
                columns: Array(repeating: GridItem(.fixed(max(width, 1)), spacing: spacing), count: columns),
                spacing: spacing
            ) {
                ForEach(cards) { card in
                    Button { tap(card) } label: {
                        CardPhoto(file: card.photoFile)
                            .frame(width: max(width, 1), height: max(height, 1))
                    }
                    .buttonStyle(SquishStyle())
                    .accessibilityLabel(card.name)
                }
            }
        }
    }
}

private struct BigCard: View {
    let card: WordCard
    let playCount: Int
    let replay: () -> Void
    @State private var isBouncing = false

    var body: some View {
        ZStack {
            Color(red: 1.0, green: 0.97, blue: 0.90).ignoresSafeArea()
            VStack(spacing: 20) {
                Button(action: replay) { CardPhoto(file: card.photoFile) }
                    .buttonStyle(SquishStyle())
                    .accessibilityLabel(card.name)
                    .scaleEffect(isBouncing ? 1.03 : 1)
                Text(card.name)
                    .font(.system(size: 56, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
            }
            .padding(24)
        }
        .task(id: playCount) {
            for _ in 0..<3 {
                withAnimation(.easeInOut(duration: 0.2)) { isBouncing = true }
                try? await Task.sleep(for: .seconds(0.2))
                withAnimation(.easeInOut(duration: 0.2)) { isBouncing = false }
                try? await Task.sleep(for: .seconds(0.2))
            }
        }
    }
}

/// 枠いっぱいに切り抜いて表示する写真。
struct CardPhoto: View {
    let file: String
    var cornerRadius: CGFloat = 28

    var body: some View {
        Color.gray.opacity(0.15)
            .overlay {
                if let image = MediaStore.image(for: file) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .allowsHitTesting(false)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius))
    }
}

private struct SquishStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}

/// 2秒長押しすると、おやモードが開く鍵。
private struct ParentLock: View {
    let open: () -> Void
    @State private var isPressing = false

    var body: some View {
        Label("長押し", systemImage: isPressing ? "lock.open.fill" : "lock.fill")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .padding(12)
            .contentShape(Rectangle())
            .onLongPressGesture(minimumDuration: 2, maximumDistance: 30, perform: open) {
                isPressing = $0
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("おやモードを開く")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { open() }
    }
}
