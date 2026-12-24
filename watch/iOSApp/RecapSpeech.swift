import SwiftUI
import AVFAudio

@MainActor
final class RecapSpeech: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    private let synth = AVSpeechSynthesizer()
    @Published var paused = false
    @Published var speaking = false
    private var current: AVSpeechUtterance?
    @Published private(set) var lines = [String]()
    @Published private(set) var index = 0
    @Published private(set) var progress = 0.0
    @Published var presenting = false
    private var rate = 0.48

    override init() {
        super.init()
        synth.delegate = self
    }

    func play(_ text: String, rate: Double, present: Bool = true) {
        stop()
        lines = text.components(separatedBy: .newlines).filter { !$0.isEmpty }
        guard !lines.isEmpty else { return }
        self.rate = rate
        index = 0
        presenting = present
        speakLine()
    }

    private func speakLine() {
        let voice = AVSpeechUtterance(string: lines[index])
        voice.voice = AVSpeechSynthesisVoice(language: "zh-CN")
        voice.rate = Float(rate)
        progress = 0
        current = voice
        speaking = true
        synth.speak(voice)
    }

    func toggle() {
        if !speaking { replay() }
        else if paused { paused = !synth.continueSpeaking() }
        else { paused = synth.pauseSpeaking(at: .immediate) }
    }

    func stop() {
        current = nil
        synth.stopSpeaking(at: .immediate)
        speaking = false
        paused = false
    }

    func replay() {
        guard !lines.isEmpty else { return }
        stop()
        index = 0
        speakLine()
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString range: NSRange,
                                      utterance: AVSpeechUtterance) {
        Task { @MainActor in
            guard self.current === utterance else { return }
            self.progress = Double(NSMaxRange(range)) / Double(max(1, utterance.speechString.utf16.count))
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            guard self.current === utterance else { return }
            self.current = nil
            if self.index + 1 < self.lines.count {
                self.index += 1
                self.speakLine()
            } else {
                self.progress = 1
                self.speaking = false
                self.paused = false
            }
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in if self.current === utterance { self.stop() } }
    }
}

@MainActor
struct VoiceSettings: View {
    @AppStorage("recap.voice.rate") private var rate = 0.48
    @AppStorage("recap.voice.auto") private var automatic = false
    @StateObject private var speech = RecapSpeech()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            BlockHeading("朗读")
            SettingGroup {
                Toggle("自动朗读清单和回复", isOn: $automatic).frame(minHeight: 56)
                Divider()
                HStack(spacing: 16) {
                    Text("语速")
                    Slider(value: $rate, in: 0.32...0.63).accessibilityLabel("语速")
                    Text(String(format: "%.1f×", rate / 0.48)).font(Ink.number(14, .medium))
                        .foregroundStyle(Ink.secondary)
                }.frame(minHeight: 56)
                Divider()
                Button {
                    if speech.speaking { speech.stop() }
                    else { speech.play(RecapGuide.basic[0], rate: rate, present: false) }
                } label: {
                    Label(speech.speaking ? "停止" : "试听", systemImage: speech.speaking ? "stop.fill" : "play.fill")
                        .foregroundStyle(Ink.accent).frame(minHeight: 56)
                }
            }
        }.onDisappear { speech.stop() }
    }
}

@MainActor
struct RecapPlayer: View {
    @ObservedObject var speech: RecapSpeech
    let title: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.down").frame(width: 44, height: 44)
                }.accessibilityLabel("关闭朗读")
                Text(title).font(.headline).lineLimit(1).frame(maxWidth: .infinity)
                Color.clear.frame(width: 44, height: 44)
            }
            if speech.lines.indices.contains(speech.index) {
                if speech.lines.count > 1 {
                    HStack {
                        Text(String(format: "%02d", speech.index + 1)).foregroundStyle(Ink.accent)
                        Text(String(format: "/ %02d", speech.lines.count)).foregroundStyle(Ink.muted)
                        Spacer()
                    }.font(Ink.number(19))
                }
                ScrollView {
                    Text(speech.lines[speech.index]).font(.largeTitle.bold()).lineSpacing(6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }.id(speech.index)
            }
            if !speech.lines.isEmpty {
                let fraction = (Double(speech.index) + speech.progress) / Double(speech.lines.count)
                ProgressView(value: min(1, fraction)).tint(Ink.accent)
                    .accessibilityLabel("朗读进度")
            }
            HStack {
                Button { speech.replay() } label: {
                    Image(systemName: "arrow.counterclockwise").frame(width: 52, height: 52)
                }.accessibilityLabel("从头重播")
                Spacer()
                Button { speech.toggle() } label: {
                    Image(systemName: speech.speaking && !speech.paused ? "pause.fill" : "play.fill")
                        .foregroundStyle(Ink.onAccent).frame(width: 76, height: 76)
                        .background(Ink.accent, in: Circle())
                }.accessibilityLabel(speech.speaking && !speech.paused ? "暂停" : "播放")
                Spacer()
                Button { speech.stop() } label: {
                    Image(systemName: "stop.fill").frame(width: 52, height: 52)
                }.accessibilityLabel("停止")
            }.font(.title).padding(.horizontal, 12)
            Button { dismiss() } label: {
                Text("返回复盘")
            }.buttonStyle(PhoneAction(primary: false))
        }.buttonStyle(.plain).padding(24).phonePage().onDisappear { speech.stop() }
    }
}
