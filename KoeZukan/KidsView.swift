import SwiftData
import SwiftUI

/// こどもモード。写真を押すと、拡大して親の声を流す。
struct KidsView: View {
    /// 1画面に並べる写真の数。大きく見せたいときは 2 にする。
    private let cardsPerPage = 4
    /// 声が終わってから一覧に戻るまでの秒数。
    private let secondsBeforeClosing: TimeInterval = 1

    private struct Showing: Equatable {
        var card: WordCard
        var playCount = 0
    }

    @Environment(AudioService.self) private var audio
    @Query(sort: \WordCard.createdAt) private var cards: [WordCard]
    @State private var showing: Showing?
    @State private var isParentMode = false

    init() {
        // 標準の白い点は、クリーム色の背景では見えにくい。
        UIPageControl.appearance().currentPageIndicatorTintColor = .systemOrange
        UIPageControl.appearance().pageIndicatorTintColor = .systemGray3
    }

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
        try? await Task.sleep(for: .seconds(seconds + secondsBeforeClosing))
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.3)) { self.showing = nil }
    }
}

/// シール帳のように、白いふちの写真を少し傾けて並べる。
private struct CardGrid: View {
    let cards: [WordCard]
    let tap: (WordCard) -> Void
    private let spacing: CGFloat = 12
    /// 傾けてもはみ出さないよう、写真を枠より少し小さくする割合。
    private let fill: CGFloat = 0.94
    /// 1枚目から順の傾き（度）。
    private let tilts: [Double] = [-3, 2.5, 2.5, -3]

    var body: some View {
        GeometryReader { proxy in
            let (columns, sticker) = layout(in: proxy.size)
            // 余った場所は写真の間に広げず、全体を中央へ寄せる。
            let slot = CGSize(width: sticker.width / fill, height: sticker.height / fill)

            LazyVGrid(
                columns: Array(repeating: GridItem(.fixed(slot.width), spacing: spacing), count: columns),
                spacing: spacing
            ) {
                ForEach(Array(cards.enumerated()), id: \.element.persistentModelID) { index, card in
                    Button { tap(card) } label: {
                        CardPhoto(file: card.photoFile, cornerRadius: 14)
                            .padding(9)
                            .background(.white, in: RoundedRectangle(cornerRadius: 22))
                            .frame(width: sticker.width, height: sticker.height)
                            .contentShape(RoundedRectangle(cornerRadius: 22))
                    }
                    .buttonStyle(StickerStyle(tilt: tilts[index % tilts.count]))
                    .accessibilityLabel(card.name)
                    .frame(width: slot.width, height: slot.height)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    /// 写真が一番大きくなる列数を選ぶ。写真が切れすぎないように、正方形に近い形にする。
    private func layout(in size: CGSize) -> (columns: Int, sticker: CGSize) {
        var best = (columns: 1, sticker: CGSize(width: 1, height: 1))
        for columns in 1...max(cards.count, 1) {
            let rows = (cards.count + columns - 1) / columns
            let width = (size.width - spacing * CGFloat(columns - 1)) / CGFloat(columns) * fill
            let height = (size.height - spacing * CGFloat(rows - 1)) / CGFloat(rows) * fill
            let sticker = CGSize(width: min(width, height * 1.3), height: min(height, width * 1.25))
            if min(width, height) > 0, sticker.width * sticker.height > best.sticker.width * best.sticker.height {
                best = (columns, sticker)
            }
        }
        return best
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

/// 押すと、シールがはがれるように浮き上がる。
private struct StickerStyle: ButtonStyle {
    let tilt: Double

    func makeBody(configuration: Configuration) -> some View {
        let isPressed = configuration.isPressed
        configuration.label
            .compositingGroup()
            .shadow(color: .black.opacity(isPressed ? 0.28 : 0.16), radius: isPressed ? 14 : 5, y: isPressed ? 10 : 3)
            .rotationEffect(.degrees(isPressed ? 0 : tilt))
            .scaleEffect(isPressed ? 1.06 : 1)
            .animation(.spring(duration: 0.25, bounce: 0.4), value: isPressed)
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
