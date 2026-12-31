# こえずかん（KoeZukan）

2歳の子ども向けの知育iOSアプリ。親が写真と声を登録し、子どもが写真を押すと親の声で名前が流れる。家族だけで使い、App Storeでの公開は予定していない。

## 現在の状態
- 最小版が完成。ビルドが通り、シミュレータ（iPhone 17 Pro）で登録、録音、再生、編集、削除の動作を確認済み（2026-12-31）。
- 実機（iPad 第10世代、iPadOS 27.2.1）に入れて動作を確認済み（2026-12-31）。iPhoneの実機とXcodeのプレビューは未確認。
- 無料のApple IDで署名しているので、入れてから7日で起動しなくなる。アプリを消さずに上から入れ直せば、写真と声は残る。
- 名前の自動入力は、シミュレータでは「No speech detected」になり動かない（iOSの認識機能を直接呼んでも同じ）。試すときは実機を使う。
- 録音中に電話などが入った場合の動作は未確認。

`xcode-select` がコマンドラインツールを指していると `xcodebuild` が失敗するので、`DEVELOPER_DIR` を付けてビルドする。

```
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -project KoeZukan.xcodeproj -scheme KoeZukan -destination 'generic/platform=iOS Simulator' build
```

## 技術
SwiftUI / SwiftData / AVFoundation / Speech / PhotosUI。iOS 17以降、Xcode 16以降、Swift 5モード。外部ライブラリなし。
`KoeZukan/` は同期フォルダなので、ファイルを足してもプロジェクトファイルの編集は不要。

## ファイル
- `KidsView.swift`：こどもモード（一覧、拡大表示、おやモードの鍵）
- `ParentView.swift`：おやモード（一覧、削除）
- `EditCardView.swift`：写真、声、名前の登録と編集
- `AudioService.swift`：録音と再生
- `VoiceClip.swift`：前後の無音の検出と切り取り
- `TrimBar.swift`：声の波形と、使う範囲の調整
- `NameRecognizer.swift`：声から名前を自動入力
- `MediaStore.swift`：写真と声のファイル保存
- `WordCard.swift`：SwiftDataのモデル（ファイル名だけを持つ）
- `Assets.xcassets`：アプリアイコン（開いた図鑑、くま、声の波）
- `Previews.swift`：プレビュー用の見本データ（声なし）
- `README.md` / `docs/`：GitHubの説明ページと紹介動画（`pv.mp4` は音あり、`pv.gif` はREADME表示用）。アプリには含まれない

## 今の設計
- 写真と声は端末内だけに保存する。音声認識も端末内で動く場合だけ使う。
- 声は同時に1つだけ流す。再生中の連打は無視する。
- 一覧は「シール帳」。白いふちの写真を少し傾けて並べ、写真が一番大きくなる列数を自動で選ぶ。
- こどもモードは1画面4枚まで。押すと拡大し、声が終わって1秒後に一覧へ戻る。
- こどもモードに広告、文字の操作ボタン、「不正解」の演出を入れない。
- おやモードの鍵は2秒長押し。
- 録音は1回押すと開始、もう1回で停止。最長10秒。
- 録音の前後の無音は自動で切り取る。波形の両端を動かして調整もできる。保存すると切り取った部分は残らない。
- 録音用と再生用の音の設定の切り替えには数秒かかることがある。画面を止めないように別のキューで行い、登録画面を閉じたときに再生用へ戻しておく。
- 署名のチームIDは `Local.xcconfig`（Gitの対象外）に置く。リポジトリは公開なので、Xcodeの画面でチームを選び直して `project.pbxproj` に `DEVELOPMENT_TEAM` が入ったら、コミット前に消す。
- Bundle Identifierは `jp.koezukan.family`。変えると別のアプリ扱いになり、登録した写真と声が引き継がれないので変更しない。

## 未確定
- アプリ名「こえずかん」は仮。

## 追加機能の候補（提案段階。作るかは未決定）
1. 声を複数登録（ママ、パパ、祖父母）
2. 1つの物に写真を複数枚
3. 2回目に押すと別の声（「ブーブー、赤いくるまだね」など）
4. 「どれかな？」クイズ
5. 子どもの声の録音
