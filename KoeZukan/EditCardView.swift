import AVFoundation
import PhotosUI
import SwiftData
import SwiftUI

/// 写真を選ぶ → 録音する → 保存、の登録画面。card が nil なら新規。
struct EditCardView: View {
    let card: WordCard?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AudioService.self) private var audio

    @State private var pickedItem: PhotosPickerItem?
    @State private var newPhoto: UIImage?
    @State private var newVoice: URL?
    @State private var name: String
    @State private var autoFilledName: String?
    @State private var errorMessage: String?

    init(card: WordCard?) {
        self.card = card
        _name = State(initialValue: card?.name ?? "")
    }

    private var photo: UIImage? { newPhoto ?? card.flatMap { MediaStore.image(for: $0.photoFile) } }
    private var voice: URL? { newVoice ?? card.flatMap { MediaStore.url(for: $0.voiceFile) } }
    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var recordLabel: (title: String, icon: String) {
        if audio.isPreparingToRecord { return ("準備しています…", "hourglass") }
        if audio.isRecording { return ("録音を止める", "stop.circle.fill") }
        return (voice == nil ? "録音する" : "録り直す", "mic.circle.fill")
    }

    private var missing: [String] {
        var items: [String] = []
        if photo == nil { items.append("写真") }
        if voice == nil { items.append("声") }
        if trimmedName.isEmpty { items.append("名前") }
        return items
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("1. 写真") {
                    PhotosPicker(selection: $pickedItem, matching: .images) {
                        if let photo {
                            Image(uiImage: photo)
                                .resizable()
                                .scaledToFit()
                                .frame(maxWidth: .infinity, maxHeight: 240)
                        } else {
                            Label("写真を選ぶ", systemImage: "photo.badge.plus")
                                .frame(maxWidth: .infinity, minHeight: 120)
                        }
                    }
                }

                Section {
                    Button(action: toggleRecording) {
                        Label(recordLabel.title, systemImage: recordLabel.icon)
                            .font(.title3.bold())
                            .foregroundStyle(audio.isPreparingToRecord ? Color.secondary : Color.red)
                            .frame(maxWidth: .infinity, minHeight: 52)
                    }
                    .disabled(audio.isPreparingToRecord)
                    if let voice, !audio.isRecording, !audio.isPreparingToRecord {
                        Button("聞いてみる", systemImage: "play.fill") { Task { await audio.play(voice) } }
                    }
                } header: {
                    Text("2. 声")
                } footer: {
                    Text("最長\(Int(AudioService.maxRecordingSeconds))秒まで録音できます")
                }

                Section("3. 名前") {
                    TextField("例：くるま", text: $name)
                }
            }
            .navigationTitle(card == nil ? "登録" : "編集")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル", action: close)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存", action: save)
                        .disabled(audio.isRecording || audio.isPreparingToRecord)
                }
            }
            .alert(
                "お知らせ",
                isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
            ) {
                Button("OK") {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
        .interactiveDismissDisabled()
        .task(id: pickedItem) { await loadPhoto() }
    }

    private func loadPhoto() async {
        guard let pickedItem else { return }
        let data = try? await pickedItem.loadTransferable(type: Data.self)
        guard !Task.isCancelled else { return }
        if let data, let image = MediaStore.downsample(data) {
            newPhoto = image
        } else {
            errorMessage = "この写真を読み込めませんでした。別の写真を選んでください。"
        }
    }

    private func toggleRecording() {
        if audio.isRecording {
            audio.stopRecording()
            return
        }
        Task {
            guard await AVAudioApplication.requestRecordPermission() else {
                errorMessage = "録音するには、「設定」アプリでこのアプリのマイクを許可してください。"
                return
            }
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString + ".m4a")
            await audio.startRecording(to: url) { succeeded in
                guard succeeded else {
                    errorMessage = "録音できませんでした。もう一度お試しください。"
                    return
                }
                removeTemporaryVoice()
                newVoice = url
                Task { await fillName(from: url) }
            }
        }
    }

    /// 名前が空か、前回の自動入力のままなら、声から名前を入れる。手で入力した名前は変えない。
    private func fillName(from url: URL) async {
        guard let recognized = await NameRecognizer.recognize(url), newVoice == url else { return }
        if trimmedName.isEmpty || name == autoFilledName {
            name = recognized
            autoFilledName = recognized
        }
    }

    private func save() {
        guard missing.isEmpty else {
            errorMessage = missing.joined(separator: "と") + "がまだ入っていません。"
            return
        }
        audio.stopPlaying()
        var created: [String] = []
        var replaced: [String] = []
        do {
            var photoFile = card?.photoFile
            var voiceFile = card?.voiceFile
            if let newPhoto {
                let file = try MediaStore.savePhoto(newPhoto)
                created.append(file)
                if let old = photoFile { replaced.append(old) }
                photoFile = file
            }
            if let newVoice {
                let file = try MediaStore.saveVoice(from: newVoice)
                created.append(file)
                if let old = voiceFile { replaced.append(old) }
                voiceFile = file
            }
            guard let photo = photoFile, let voice = voiceFile else { return }

            if let card {
                card.name = trimmedName
                card.photoFile = photo
                card.voiceFile = voice
            } else {
                context.insert(WordCard(name: trimmedName, photoFile: photo, voiceFile: voice))
            }
            try context.save()
            replaced.forEach(MediaStore.delete)
            close()
        } catch {
            context.rollback()
            created.forEach(MediaStore.delete)
            errorMessage = "保存できませんでした。端末の空き容量を確認してください。"
        }
    }

    private func close() {
        audio.cancelRecording()
        audio.stopPlaying()
        audio.preparePlayback()
        removeTemporaryVoice()
        dismiss()
    }

    private func removeTemporaryVoice() {
        if let newVoice { try? FileManager.default.removeItem(at: newVoice) }
        newVoice = nil
    }
}
