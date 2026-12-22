import SwiftUI
import AVFAudio

@MainActor
final class RecapSpeech: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    private let synth = AVSpeechSynthesizer()
    @Published var paused = false
    @Published var speaking = false
    private var current: AVSpeechUtterance?
    private var previous = ""

    override init() {
        super.init()
        synth.delegate = self
    }

    func play(_ text: String, rate: Double) {
        stop()
        previous = text
        let voice = AVSpeechUtterance(string: text)
        voice.voice = AVSpeechSynthesisVoice(language: "zh-CN")
        voice.rate = Float(rate)
        current = voice
        speaking = true
        synth.speak(voice)
    }

    func toggle() {
        if paused { paused = !synth.continueSpeaking() }
        else { paused = synth.pauseSpeaking(at: .immediate) }
    }

    func stop() {
        current = nil
        synth.stopSpeaking(at: .immediate)
        speaking = false
        paused = false
    }

    func replay(rate: Double) { if !previous.isEmpty { play(previous, rate: rate) } }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in if self.current === utterance { self.stop() } }
    }
}

struct GuidePanel: View {
    let message: RecapMessage
    @ObservedObject var speech: RecapSpeech
    @AppStorage("recap.voice.rate") var rate = 0.48
    @AppStorage("recap.voice.auto") var automatic = false

    var body: some View {
        Section {
            ForEach(Array(message.text.components(separatedBy: "\n").enumerated()), id: \.offset) { i, line in
                HStack(alignment: .firstTextBaseline) {
                    Text("\(i + 1)").monospacedDigit().foregroundStyle(Ink.accent)
                    Text(line)
                }
            }
            HStack {
                Button("听清单") { speech.play(message.text, rate: rate) }
                Spacer()
                Button(speech.paused ? "继续" : "暂停") { speech.toggle() }.disabled(!speech.speaking)
                Button("停止") { speech.stop() }.disabled(!speech.speaking)
                Button("重播") { speech.replay(rate: rate) }
            }.buttonStyle(.borderless)
            DisclosureGroup("朗读设置") {
                Toggle("自动朗读清单和回复", isOn: $automatic)
                HStack { Text("语速"); Slider(value: $rate, in: 0.32...0.63) }
            }
        } header: {
            Text(message.model == nil ? "基础五问" : "本场五问 · \(message.model ?? "")")
        } footer: { Text("可用微信输入法一次回答，不必逐题填写。") }
    }
}
