import SwiftData
import SwiftUI

/// おやモード。登録した写真の一覧、追加、編集、削除。
struct ParentView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AudioService.self) private var audio
    @Query(sort: \WordCard.createdAt) private var cards: [WordCard]
    @State private var isAdding = false
    @State private var editing: WordCard?
    @State private var deleting: WordCard?

    var body: some View {
        NavigationStack {
            List {
                ForEach(cards) { card in
                    row(card)
                        .swipeActions {
                            Button("削除") { deleting = card }
                                .tint(.red)
                        }
                }
            }
            .overlay {
                if cards.isEmpty {
                    ContentUnavailableView(
                        "まだ登録がありません", systemImage: "photo.badge.plus",
                        description: Text("右上の＋から、写真と声を登録してください")
                    )
                }
            }
            .navigationTitle("おやモード")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("こどもモードへ") {
                        audio.stopPlaying()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("追加", systemImage: "plus") { isAdding = true }
                }
            }
            .sheet(isPresented: $isAdding) { EditCardView(card: nil) }
            .sheet(item: $editing) { EditCardView(card: $0) }
            .alert(
                "削除しますか？",
                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                presenting: deleting
            ) { card in
                Button("削除", role: .destructive) { delete(card) }
                Button("キャンセル", role: .cancel) {}
            } message: { card in
                Text("「\(card.name)」の写真と声を削除します。元には戻せません。")
            }
        }
    }

    private func row(_ card: WordCard) -> some View {
        let voice = MediaStore.url(for: card.voiceFile)
        let isPlaying = voice != nil && audio.playingURL == voice
        return HStack(spacing: 14) {
            Button { editing = card } label: {
                HStack(spacing: 14) {
                    CardPhoto(file: card.photoFile, cornerRadius: 10)
                        .frame(width: 60, height: 60)
                    Text(card.name)
                        .font(.headline)
                        .foregroundStyle(Color.primary)
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(isPlaying ? "再生を止める" : "声を聞く", systemImage: isPlaying ? "stop.fill" : "play.fill") {
                if let voice { audio.togglePlaying(voice) }
            }
            .labelStyle(.iconOnly)
            .font(.title3)
            .frame(width: 44, height: 44)
            .buttonStyle(.borderless)
        }
    }

    private func delete(_ card: WordCard) {
        audio.stopPlaying()
        let files = [card.photoFile, card.voiceFile]
        context.delete(card)
        do {
            try context.save()
            files.forEach(MediaStore.delete)
        } catch {
            context.rollback()
        }
    }
}
