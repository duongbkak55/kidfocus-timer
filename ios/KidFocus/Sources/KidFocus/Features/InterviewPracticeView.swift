// InterviewPracticeView — luyện phỏng vấn native, bản "vui nhộn" cho bé (I6):
// - Linh vật cú vector OwlMascotView đổi mood theo hành động (nghe/ghi âm/nói/suy nghĩ/hoan hô)
// - Thẻ câu hỏi pastel xoay vòng, huy hiệu cấp độ (emoji) + sao độ khó
// - ConfettiView + RewardChime (chuông nhạc tổng hợp) khi bé ghi âm xong và ở màn Celebration
// - Ngân hàng câu hỏi từ bundle www/interview-questions.json, TTS AVSpeechSynthesizer,
//   ghi âm AVAudioRecorder + phát lại AVAudioPlayer, kịch bản phụ huynh (InterviewScenarioCodec)

import AVFoundation
import Combine
import Foundation
import KidFocusCore
import Observation
import SwiftUI

@MainActor
@Observable
final class InterviewPracticeModel: NSObject {
    var questions: [InterviewQuestion] = []
    var scenarios: [InterviewScenario] = []
    var levelFilter: Int?
    var locale: String
    var drawn: [InterviewQuestion] = []
    var praise = ""
    var lastPraiseIndex: Int?
    var errorMessage: String?

    // Linh vật + ăn mừng
    var mood: OwlMood = .happy
    var isSpeaking = false
    var celebrating = false

    // Recorder / player state
    var isRecording = false
    var isPlaying = false
    var recordingURL: URL?
    var lastRecordingURL: URL?

    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private var speechPlayer: AVAudioPlayer?
    @ObservationIgnored private var ttsTask: Task<Void, Never>?
    @ObservationIgnored private var ttsCache: [String: Data] = [:]
    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var store: AppStore

    private nonisolated static let interviewTtsURL = URL(string: "https://api.kidfocus.134-185-83-168.sslip.io/api/interviewTts")!

    init(store: AppStore) {
        self.store = store
        self.locale = Locale.current.language.languageCode?.identifier == "en" ? localeEn : localeVi
        super.init()
        synthesizer.delegate = self
        loadQuestions()
        loadScenarios()
    }

    private var profileId: String { store.activeProfileId }

    func loadQuestions() {
        guard let url = Bundle.main.url(forResource: "interview-questions", withExtension: "json", subdirectory: "www"),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            questions = []
            return
        }
        questions = InterviewQuestionBank.parse(text)
    }

    func loadScenarios() {
        let key = InterviewScenarioCodec.keyFor(profileId)
        scenarios = InterviewScenarioCodec.decode(UserDefaults.standard.string(forKey: key))
    }

    func saveScenarios() {
        let key = InterviewScenarioCodec.keyFor(profileId)
        let json = InterviewScenarioCodec.encode(scenarios)
        UserDefaults.standard.set(json, forKey: key)
    }

    var visibleQuestions: [InterviewQuestion] {
        InterviewQuestionBank.filter(questions, levelFilter)
    }

    var levels: [Int] { InterviewQuestionBank.levels(questions) }

    func drawQuestions() {
        mood = .thinking
        drawn = InterviewQuestionBank.draw(visibleQuestions, InterviewQuestionBank.maxDraw)
        Task {
            try? await Task.sleep(nanoseconds: 900_000_000)
            mood = .happy
        }
    }

    // MARK: Ăn mừng (confetti + chuông + cú hoan hô)

    /// Khen + pháo hoa + chuông khi bé hoàn thành một lượt (ghi âm xong hoặc bấm Hoàn thành).
    func celebrate() {
        praiseForAnswer()
        celebrating = true
        mood = .cheering
        RewardChime.play(settings: store.settings)
        Task {
            try? await Task.sleep(nanoseconds: 3_500_000_000)
            celebrating = false
            if !isRecording, !isSpeaking { mood = .happy }
        }
    }

    // MARK: TTS (ưu tiên giọng trẻ em / neural từ OCI /api/interviewTts giống Android, fallback AVSpeechSynthesizer)

    func speak(_ text: String, questionId: String? = nil, isAnswer: Bool = false) {
        guard !text.isEmpty else { return }
        stopSpeaking()
        mood = .speaking
        isSpeaking = true

        guard let qid = questionId, !qid.isEmpty else {
            speakOffline(text, isAnswer: isAnswer)
            return
        }

        let currentLocale = locale
        let cacheKey = "\(qid)|\(currentLocale)|\(isAnswer ? "answer" : "question")"
        if let cached = ttsCache[cacheKey] {
            playTtsAudio(cached, fallbackText: text, isAnswer: isAnswer)
            return
        }

        ttsTask = Task {
            do {
                let data = try await Self.fetchInterviewTts(questionId: qid, locale: currentLocale, isAnswer: isAnswer)
                guard !Task.isCancelled else { return }
                ttsCache[cacheKey] = data
                playTtsAudio(data, fallbackText: text, isAnswer: isAnswer)
            } catch {
                guard !Task.isCancelled else { return }
                speakOffline(text, isAnswer: isAnswer)
            }
        }
    }

    private nonisolated static func fetchInterviewTts(questionId: String, locale: String, isAnswer: Bool) async throws -> Data {
        var req = URLRequest(url: interviewTtsURL)
        req.httpMethod = "POST"
        req.timeoutInterval = 18
        req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        let payload: [String: String] = [
            "locale": locale,
            "kind": isAnswer ? "answer" : "question",
            "questionId": questionId,
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: payload)
        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              let contentType = http.value(forHTTPHeaderField: "Content-Type")?.lowercased(),
              contentType.contains("audio"),
              !data.isEmpty,
              data.count <= 512 * 1024 else {
            throw URLError(.badServerResponse)
        }
        return data
    }

    private func playTtsAudio(_ data: Data, fallbackText: String, isAnswer: Bool) {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
            let audioPlayer = try AVAudioPlayer(data: data)
            speechPlayer = audioPlayer
            audioPlayer.prepareToPlay()
            audioPlayer.play()
            isSpeaking = true
            mood = .speaking
            ttsTask = Task {
                while speechPlayer?.isPlaying == true {
                    try? await Task.sleep(nanoseconds: 120_000_000)
                }
                guard !Task.isCancelled else { return }
                isSpeaking = false
                if !isRecording, !celebrating { mood = .happy }
            }
        } catch {
            speakOffline(fallbackText, isAnswer: isAnswer)
        }
    }

    private func speakOffline(_ text: String, isAnswer: Bool) {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default)
        try? session.setActive(true)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: locale == localeEn ? "en-US" : "vi-VN")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.95
        utterance.pitchMultiplier = isAnswer ? 1.25 : 1.05
        mood = .speaking
        synthesizer.speak(utterance)
    }

    func stopSpeaking() {
        ttsTask?.cancel()
        ttsTask = nil
        speechPlayer?.stop()
        speechPlayer = nil
        synthesizer.stopSpeaking(at: .immediate)
        isSpeaking = false
    }

    // MARK: Ghi âm / phát lại (AVAudioRecorder + AVAudioPlayer)

    func requestMicPermission() async -> Bool {
        await AVAudioApplication.requestRecordPermission()
    }

    func startRecording() async -> Bool {
        guard await requestMicPermission() else {
            errorMessage = String(localized: "interview.error.mic")
            return false
        }
        stopSpeaking()
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("interview-\(UUID().uuidString).m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44_100,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
        ]
        do {
            recorder = try AVAudioRecorder(url: url, settings: settings)
            recorder?.record()
            recordingURL = url
            isRecording = true
            mood = .listening
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func stopRecording() {
        recorder?.stop()
        recorder = nil
        isRecording = false
        if let url = recordingURL {
            lastRecordingURL = url
        }
        // Bé ghi âm xong -> ăn mừng!
        celebrate()
    }

    func playLastRecording() {
        guard let url = lastRecordingURL else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
            player = try AVAudioPlayer(contentsOf: url)
            player?.play()
            isPlaying = true
            mood = .speaking
            Task {
                while player?.isPlaying == true {
                    try? await Task.sleep(nanoseconds: 200_000_000)
                }
                await MainActor.run {
                    isPlaying = false
                    if !isRecording, !isSpeaking, !celebrating { mood = .happy }
                }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func stopPlayback() {
        player?.stop()
        isPlaying = false
    }

    func praiseForAnswer() {
        let index = pickPraiseIndex(
            praiseCount: interviewPraiseMessages.count,
            randomIndex: Int.random(in: 0..<1000),
            previousIndex: lastPraiseIndex
        )
        lastPraiseIndex = index
        praise = interviewPraiseMessages[index]
    }

    // MARK: Scenarios CRUD

    func saveScenario(name: String, pairs: [InterviewScenarioPair], existingId: String? = nil) {
        var updated = scenarios
        if let existingId, let index = updated.firstIndex(where: { $0.id == existingId }) {
            updated[index] = InterviewScenario(
                id: existingId, name: name, locale: locale, pairs: pairs)
        } else {
            updated.append(InterviewScenario.new(name: name, locale: locale, pairs: pairs))
        }
        scenarios = updated
        saveScenarios()
    }

    func deleteScenario(_ id: String) {
        scenarios.removeAll { $0.id == id }
        saveScenarios()
    }
}

/// Cập nhật mood của cú theo TTS (delegate chạy thread bất kỳ -> nhảy về main).
extension InterviewPracticeModel: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        Task { @MainActor in isSpeaking = true; if !isRecording { mood = .speaking } }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            isSpeaking = false
            if !isRecording, !celebrating { mood = .happy }
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            isSpeaking = false
            if !isRecording, !celebrating { mood = .happy }
        }
    }
}

@MainActor
struct InterviewPracticeView: View {
    @State private var model: InterviewPracticeModel
    @Environment(\.dismiss) private var dismiss
    @State private var showAnswer: [String: Bool] = [:]
    @State private var showScenarioEditor = false

    /// Bảng màu pastel xoay vòng cho thẻ câu hỏi.
    private static let pastels: [Color] = [
        Color(red: 1.00, green: 0.87, blue: 0.78), // đào ấm
        Color(red: 0.78, green: 0.90, blue: 1.00), // da trời
        Color(red: 0.80, green: 0.95, blue: 0.85), // mint
        Color(red: 0.89, green: 0.84, blue: 1.00), // lavender
        Color(red: 1.00, green: 0.96, blue: 0.75), // bơ vàng
    ]

    private static let levelBadges = ["🌱", "🌿", "🌳", "🚀", "👑"]

    init(store: AppStore) {
        _model = State(wrappedValue: InterviewPracticeModel(store: store))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    mascotHeader
                    controls
                    if !model.drawn.isEmpty {
                        drawnSection
                    } else {
                        questionList
                    }
                    scenariosSection
                }
                .padding()
            }
            .background(ConfettiView(active: model.celebrating))
            .navigationTitle(String(localized: "interview.title"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "common.close")) { dismiss() }
                }
            }
            .sheet(isPresented: $showScenarioEditor) {
                NavigationStack {
                    ScenarioEditorView(model: model)
                }
            }
            .alert(String(localized: "interview.error.title"), isPresented: Binding(
                get: { model.errorMessage != nil },
                set: { if !$0 { model.errorMessage = nil } }
            )) {
                Button(String(localized: "common.close")) { model.errorMessage = nil }
            } message: {
                Text(model.errorMessage ?? "")
            }
            .overlay {
                if model.celebrating {
                    celebrationOverlay
                }
            }
        }
    }

    // MARK: Linh vật cú + đầu màn

    private var mascotHeader: some View {
        VStack(spacing: 8) {
            OwlMascotView(mood: model.mood, size: 110)
            Text("interview.subtitle")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if !model.praise.isEmpty {
                Text(model.praise)
                    .font(.headline)
                    .foregroundStyle(.green)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Picker(String(localized: "interview.locale"), selection: $model.locale) {
                    Text("Tiếng Việt").tag(localeVi)
                    Text("English").tag(localeEn)
                }
                .pickerStyle(.segmented)
                Spacer()
                Picker(String(localized: "interview.level"), selection: Binding(get: {
                    model.levelFilter
                }, set: { model.levelFilter = $0 })) {
                    Text(String(localized: "interview.allLevels")).tag(nil as Int?)
                    ForEach(model.levels, id: \.self) { level in
                        Text(interviewLevelStars(level)).tag(level as Int?)
                    }
                }
                .pickerStyle(.menu)
            }
            HStack(spacing: 12) {
                Button {
                    model.drawQuestions()
                    model.stopSpeaking()
                } label: {
                    Label(String(localized: "interview.draw"), systemImage: "shuffle")
                }
                .buttonStyle(.borderedProminent)
                Button {
                    if model.isRecording {
                        model.stopRecording()
                    } else {
                        Task { _ = await model.startRecording() }
                    }
                } label: {
                    Label(
                        model.isRecording ? String(localized: "interview.stopRecord") : String(localized: "interview.record"),
                        systemImage: model.isRecording ? "stop.circle.fill" : "mic.circle.fill"
                    )
                }
                .buttonStyle(.bordered)
                .tint(model.isRecording ? .red : .primary)
                Button {
                    if model.isPlaying { model.stopPlayback() } else { model.playLastRecording() }
                } label: {
                    Label(
                        model.isPlaying ? String(localized: "interview.stopPlay") : String(localized: "interview.play"),
                        systemImage: model.isPlaying ? "stop.fill" : "play.circle"
                    )
                }
                .buttonStyle(.bordered)
                .disabled(model.lastRecordingURL == nil)
                if !model.drawn.isEmpty {
                    Button {
                        model.celebrate()
                    } label: {
                        Label(String(localized: "interview.finish"), systemImage: "flag.checkered")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                }
            }
        }
    }

    // MARK: Thẻ câu hỏi pastel

    private var drawnSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("interview.drawn")
                .font(.headline)
            ForEach(Array(model.drawn.enumerated()), id: \.element.id) { index, question in
                QuestionCard(
                    question: question,
                    locale: model.locale,
                    color: Self.pastels[index % Self.pastels.count],
                    showAnswer: Binding(get: { showAnswer[question.id] ?? false }, set: { showAnswer[question.id] = $0 }),
                    onSpeak: { model.speak(question.text(model.locale).question, questionId: question.id) },
                    onSpeakAnswer: { model.speak(question.text(model.locale).answer, questionId: question.id, isAnswer: true) }
                )
            }
        }
    }

    private var questionList: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(String(localized: "interview.bank")): \(model.visibleQuestions.count)")
                .font(.headline)
            ForEach(Array(model.visibleQuestions.prefix(30).enumerated()), id: \.element.id) { index, question in
                QuestionCard(
                    question: question,
                    locale: model.locale,
                    color: Self.pastels[index % Self.pastels.count],
                    showAnswer: Binding(get: { showAnswer[question.id] ?? false }, set: { showAnswer[question.id] = $0 }),
                    onSpeak: { model.speak(question.text(model.locale).question, questionId: question.id) },
                    onSpeakAnswer: { model.speak(question.text(model.locale).answer, questionId: question.id, isAnswer: true) }
                )
            }
        }
    }

    // MARK: Kịch bản phụ huynh

    private var scenariosSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("interview.scenarios")
                    .font(.headline)
                Spacer()
                Button {
                    showScenarioEditor = true
                } label: {
                    Label(String(localized: "interview.newScenario"), systemImage: "plus")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            ForEach(model.scenarios) { scenario in
                VStack(alignment: .leading, spacing: 4) {
                    Text(scenario.name).font(.subheadline.bold())
                    Text("\(scenario.pairs.count) \(String(localized: "interview.pairs")) • \(scenario.locale)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.purple.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
                .swipeActions {
                    Button(role: .destructive) { model.deleteScenario(scenario.id) } label: {
                        Label(String(localized: "common.delete"), systemImage: "trash")
                    }
                }
            }
        }
    }

    // MARK: Màn ăn mừng cuối

    private var celebrationOverlay: some View {
        ZStack {
            Color.black.opacity(0.25)
            VStack(spacing: 16) {
                OwlMascotView(mood: .cheering, size: 150)
                Text(String(localized: "interview.celebration"))
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                if !model.praise.isEmpty {
                    Text(model.praise)
                        .font(.headline)
                        .foregroundStyle(.yellow)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(32)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28))
            .padding()
        }
        .ignoresSafeArea()
    }
}

// MARK: - Thẻ câu hỏi pastel

@MainActor
private struct QuestionCard: View {
    let question: InterviewQuestion
    let locale: String
    let color: Color
    @Binding var showAnswer: Bool
    let onSpeak: () -> Void
    let onSpeakAnswer: () -> Void

    private var levelBadge: String {
        let badges = ["🌱", "🌿", "🌳", "🚀", "👑"]
        let level = min(max(question.level, 1), 5)
        return badges[level - 1]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                // Huy hiệu cấp độ (emoji trong vòng tròn trắng)
                Text(levelBadge)
                    .font(.title3)
                    .padding(7)
                    .background(.white.opacity(0.75), in: Circle())
                // Sao độ khó
                Text(interviewLevelStars(question.level))
                    .font(.caption)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.white.opacity(0.55), in: Capsule())
                Spacer()
                Button { onSpeak() } label: {
                    Label(String(localized: "interview.speakQuestion"), systemImage: "speaker.wave.2")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(.primary)
            }
            Text(question.text(locale).question)
                .font(.subheadline.bold())
            HStack {
                Button { showAnswer.toggle() } label: {
                    Label(
                        showAnswer ? String(localized: "interview.hideAnswer") : String(localized: "interview.showAnswer"),
                        systemImage: showAnswer ? "eye.slash" : "eye"
                    )
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(.primary)
                if showAnswer {
                    Button { onSpeakAnswer() } label: {
                        Label(String(localized: "interview.speakAnswer"), systemImage: "speaker.wave.2.fill")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .tint(.primary)
                }
            }
            if showAnswer {
                Text(question.text(locale).answer)
                    .font(.footnote)
                    .foregroundStyle(.primary.opacity(0.75))
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.white.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
            }
        }
        .padding()
        .background(color, in: RoundedRectangle(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(.white.opacity(0.7), lineWidth: 2)
        )
    }
}

@MainActor
private struct ScenarioEditorView: View {
    @Bindable var model: InterviewPracticeModel
    @State private var name = ""
    @State private var pairs: [InterviewScenarioPair] = []
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            Section(String(localized: "interview.scenarioName")) {
                TextField(String(localized: "interview.scenarioName"), text: $name)
            }
            Section(String(localized: "interview.pairs")) {
                ForEach(pairs.indices, id: \.self) { index in
                    VStack(alignment: .leading) {
                        TextField(String(localized: "interview.question"), text: $pairs[index].question)
                        TextField(String(localized: "interview.answer"), text: $pairs[index].answer)
                    }
                }
                .onDelete { pairs.remove(atOffsets: $0) }
                Button {
                    pairs.append(InterviewScenarioPair(question: "", answer: ""))
                } label: {
                    Label(String(localized: "interview.addPair"), systemImage: "plus")
                }
            }
        }
        .navigationTitle(String(localized: "interview.newScenario"))
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "common.save")) {
                    let cleaned = pairs.filter { !$0.question.trimmingCharacters(in: .whitespaces).isEmpty
                        && !$0.answer.trimmingCharacters(in: .whitespaces).isEmpty }
                    model.saveScenario(name: name, pairs: cleaned)
                    dismiss()
                }
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty
                          || pairs.allSatisfy { $0.question.trimmingCharacters(in: .whitespaces).isEmpty })
            }
            ToolbarItem(placement: .cancellationAction) {
                Button(String(localized: "common.cancel")) { dismiss() }
            }
        }
    }
}
