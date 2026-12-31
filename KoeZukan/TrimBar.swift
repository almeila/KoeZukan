import SwiftUI

/// 声の波形。両端のつまみを動かして、使う範囲を決める。
struct TrimBar: View {
    @Binding var clip: VoiceClip
    let onDrag: () -> Void

    private enum Edge { case start, end }

    private let handleWidth: CGFloat = 16
    /// 指で押しやすいように、つまみの反応する幅は見た目より広くする。
    private let touchWidth: CGFloat = 36
    @State private var rangeBeforeDrag: ClosedRange<TimeInterval>?

    var body: some View {
        GeometryReader { proxy in
            let width = max(proxy.size.width - touchWidth * 2, 1)
            let startX = touchWidth + width * clip.range.lowerBound / clip.duration
            let endX = touchWidth + width * clip.range.upperBound / clip.duration

            ZStack(alignment: .leading) {
                waveform
                    .frame(width: width)
                    .offset(x: touchWidth)
                RoundedRectangle(cornerRadius: 4)
                    .stroke(Color.accentColor, lineWidth: 2)
                    .frame(width: max(endX - startX, 1))
                    .offset(x: startX)
                handle(.start, width: width)
                    .offset(x: startX - touchWidth)
                handle(.end, width: width)
                    .offset(x: endX)
            }
        }
        .frame(height: 64)
    }

    private var waveform: some View {
        Canvas { context, size in
            let barCount = max(Int(size.width / 4), 1)
            let peak = max(clip.levels.max() ?? 0, 0.001)
            for bar in 0..<barCount {
                let from = clip.levels.count * bar / barCount
                let to = max(clip.levels.count * (bar + 1) / barCount, from + 1)
                let level = clip.levels[from..<min(to, clip.levels.count)].max() ?? 0
                let height = max(CGFloat(level / peak) * (size.height - 12), 2)
                let time = clip.duration * (Double(bar) + 0.5) / Double(barCount)
                context.fill(
                    Path(roundedRect: CGRect(
                        x: CGFloat(bar) * 4, y: (size.height - height) / 2, width: 2.5, height: height
                    ), cornerRadius: 1),
                    with: .color(clip.range.contains(time) ? .accentColor : .gray.opacity(0.35))
                )
            }
        }
        .accessibilityHidden(true)
    }

    private func handle(_ edge: Edge, width: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 5)
            .fill(Color.accentColor)
            .overlay { Capsule().fill(.white).frame(width: 3, height: 20) }
            .frame(width: handleWidth)
            .frame(width: touchWidth, alignment: edge == .start ? .trailing : .leading)
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .onChanged { value in
                        if rangeBeforeDrag == nil { onDrag() }
                        let before = rangeBeforeDrag ?? clip.range
                        rangeBeforeDrag = before
                        move(edge, from: before, by: value.translation.width / width * clip.duration)
                    }
                    .onEnded { _ in rangeBeforeDrag = nil }
            )
            .accessibilityElement()
            .accessibilityLabel(edge == .start ? "声の始まり" : "声の終わり")
            .accessibilityValue(seconds(edge == .start ? clip.range.lowerBound : clip.range.upperBound))
            .accessibilityAdjustableAction { direction in
                move(edge, from: clip.range, by: direction == .increment ? 0.1 : -0.1)
            }
    }

    private func move(_ edge: Edge, from before: ClosedRange<TimeInterval>, by change: TimeInterval) {
        let shortest = min(VoiceClip.minimumLength, clip.duration)
        switch edge {
        case .start:
            let start = min(max(before.lowerBound + change, 0), max(before.upperBound - shortest, 0))
            clip.range = start...before.upperBound
        case .end:
            let end = max(min(before.upperBound + change, clip.duration), min(before.lowerBound + shortest, clip.duration))
            clip.range = before.lowerBound...end
        }
    }

    private func seconds(_ value: TimeInterval) -> String {
        value.formatted(.number.precision(.fractionLength(1))) + "秒"
    }
}
