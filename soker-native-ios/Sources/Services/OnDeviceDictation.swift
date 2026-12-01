import AVFAudio
import Speech

@MainActor
final class OnDeviceDictation: ObservableObject {
    enum Phase { case idle, preparing, listening }
    @Published private(set) var phase = Phase.idle
    private let engine = AVAudioEngine()
    private var task: SFSpeechRecognitionTask?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var installedTap = false
    private var audioSessionActive = false
    private var session = UUID()

    func start(update: @escaping (String) -> Void, feedback: @escaping (String) -> Void) async {
        guard phase == .idle else { return }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "zh-CN")), recognizer.supportsOnDeviceRecognition, recognizer.isAvailable else {
            feedback("这台设备暂时不能离线听写，可以直接打字。")
            return
        }
        let id = UUID()
        session = id
        phase = .preparing
        let permission = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard id == session else { return }
        guard permission == .authorized, await AVAudioApplication.requestRecordPermission() else {
            if id == session { stop(); feedback("语音输入需要麦克风和听写权限，你也可以直接打字。") }
            return
        }
        guard id == session else { return }
        do {
            let audio = AVAudioSession.sharedInstance()
            try audio.setCategory(.record, mode: .measurement, options: .duckOthers)
            try audio.setActive(true)
            audioSessionActive = true
            let node = engine.inputNode
            let format = node.outputFormat(forBus: 0)
            guard format.channelCount > 0, format.sampleRate > 0 else {
                stop(); feedback("没有可用的麦克风，可以直接打字。"); return
            }
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.requiresOnDeviceRecognition = true
            request.shouldReportPartialResults = true
            self.request = request
            node.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in request.append(buffer) }
            installedTap = true
            engine.prepare()
            try engine.start()
            phase = .listening
            task = recognizer.recognitionTask(with: request) { [weak self] result, error in
                let words = result?.bestTranscription.formattedString
                let finished = result?.isFinal == true || error != nil
                Task { @MainActor in
                    guard let self, self.session == id else { return }
                    if let words, !words.isEmpty { update(words) }
                    if finished {
                        self.stop()
                        if error != nil && words == nil { feedback("听写中断了，可以重试或继续打字。") }
                    }
                }
            }
        } catch { stop(); feedback("麦克风暂时无法使用，可以直接打字。") }
    }

    func stop() {
        session = UUID()
        engine.stop()
        if installedTap { engine.inputNode.removeTap(onBus: 0); installedTap = false }
        request?.endAudio(); task?.cancel()
        request = nil; task = nil
        if audioSessionActive {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            audioSessionActive = false
        }
        phase = .idle
    }
}
