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

    func draw(count: Int) {
        mood = .thinking
        drawn = InterviewQuestionBank.draw(visibleQuestions, count)
        Task {
            try? await Task.sleep(nanoseconds: 900_000_000)
            mood = .happy
        }
    }

    func drawQuestions() {
        draw(count: InterviewQuestionBank.maxDraw)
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

// MARK: - Đa màn hình luyện phỏng vấn đồng bộ 1:1 với Android (InterviewScreens.kt)

private enum InterviewStep: Int, CaseIterable {
    case listenQuestion = 0
    case listenSample = 1
    case yourTurn = 2
}

private enum InterviewRoute: Hashable {
    case picker
    case drawSetup
    case practiceSingle(questionId: String)
    case practiceDraw(questionIds: [String], index: Int)
    case practiceScenario(scenarioId: String, index: Int)
    case celebration
}

private struct InterviewPastelPalette {
    let container: Color
    let border: Color
    let badgeBg: Color
    let accent: Color

    static let all: [InterviewPastelPalette] = [
        .init(container: Color(red: 1.00, green: 0.95, blue: 0.91), border: Color(red: 1.00, green: 0.72, blue: 0.54), badgeBg: Color(red: 1.00, green: 0.87, blue: 0.77), accent: Color(red: 0.90, green: 0.32, blue: 0.00)),
        .init(container: Color(red: 0.92, green: 0.97, blue: 1.00), border: Color(red: 0.51, green: 0.83, blue: 0.98), badgeBg: Color(red: 0.80, green: 0.94, blue: 1.00), accent: Color(red: 0.01, green: 0.47, blue: 0.74)),
        .init(container: Color(red: 0.93, green: 0.98, blue: 0.95), border: Color(red: 0.50, green: 0.80, blue: 0.77), badgeBg: Color(red: 0.78, green: 0.95, blue: 0.87), accent: Color(red: 0.00, green: 0.41, blue: 0.36)),
        .init(container: Color(red: 1.00, green: 0.98, blue: 0.90), border: Color(red: 1.00, green: 0.84, blue: 0.31), badgeBg: Color(red: 1.00, green: 0.94, blue: 0.70), accent: Color(red: 0.96, green: 0.50, blue: 0.09)),
        .init(container: Color(red: 0.96, green: 0.93, blue: 1.00), border: Color(red: 0.81, green: 0.58, blue: 0.85), badgeBg: Color(red: 0.90, green: 0.82, blue: 1.00), accent: Color(red: 0.42, green: 0.11, blue: 0.60)),
    ]

    static func forIndex(_ index: Int) -> InterviewPastelPalette {
        all[((index % all.count) + all.count) % all.count]
    }
}

private func interviewTopicIcon(questionText: String, level: Int) -> String {
    let q = questionText.lowercased()
    if ["nói dối", "thật", "lỗi", "honest", "lie", "truth", "mistake", "sorry"].contains(where: q.contains) { return "💖" }
    if ["gia đình", "bố", "mẹ", "family", "mom", "dad", "parent", "nhà", "home"].contains(where: q.contains) { return "🏠" }
    if ["học", "lớp", "trường", "sách", "school", "class", "study", "book", "teacher", "cô", "thầy"].contains(where: q.contains) { return "📚" }
    if ["bạn", "friend", "chia sẻ", "share", "giúp", "help"].contains(where: q.contains) { return "🤝" }
    if ["thích", "mơ", "ước", "tương lai", "dream", "wish", "favorite", "hobby", "vẽ", "nhạc"].contains(where: q.contains) { return "🌈" }
    if ["con vật", "chó", "mèo", "cây", "animal", "pet", "dog", "cat", "nature"].contains(where: q.contains) { return "🐾" }
    if ["chọn", "khó", "dễ", "thử thách", "choose", "hard", "brave", "try"].contains(where: q.contains) { return "🚀" }
    switch level {
    case 1: return "🌱"
    case 2: return "🌼"
    case 3: return "🎈"
    case 4: return "🌟"
    default: return "🏆"
    }
}

private let interviewPinkStart = Color(red: 0.93, green: 0.25, blue: 0.48)
private let interviewPinkEnd = Color(red: 0.85, green: 0.11, blue: 0.38)
private let interviewPinkDeep = Color(red: 0.76, green: 0.09, blue: 0.36)
private let interviewPinkSoft = Color(red: 0.99, green: 0.89, blue: 0.93)
private let interviewPinkBubble = Color(red: 1.00, green: 0.96, blue: 0.97)
private let interviewPinkBorder = Color(red: 0.96, green: 0.56, blue: 0.69)
/// Chữ đậm tương phản cao cho mọi thẻ pastel sáng (đọc rõ trên cả Dark Mode & Light Mode).
private let interviewLightCardInk = Color(red: 0.12, green: 0.14, blue: 0.20)

@MainActor
struct InterviewPracticeView: View {
    @State private var model: InterviewPracticeModel
    @State private var path: [InterviewRoute] = []
    @State private var showScenarioEditor = false
    @Environment(\.dismiss) private var dismiss

    init(store: AppStore) {
        _model = State(wrappedValue: InterviewPracticeModel(store: store))
    }

    var body: some View {
        NavigationStack(path: $path) {
            InterviewHomeScreen(
                model: model,
                onPickMode: { path.append(.picker) },
                onDrawMode: { path.append(.drawSetup) },
                onScenario: { scenario in
                    guard !scenario.pairs.isEmpty else { return }
                    path.append(.practiceScenario(scenarioId: scenario.id, index: 0))
                },
                onAddScenario: { showScenarioEditor = true }
            )
            .navigationTitle(String(localized: "interview.title"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "common.close")) {
                        model.stopSpeaking()
                        model.stopRecording()
                        dismiss()
                    }
                }
            }
            .navigationDestination(for: InterviewRoute.self) { route in
                switch route {
                case .picker:
                    InterviewPickerScreen(model: model) { question in
                        path.append(.practiceSingle(questionId: question.id))
                    }
                case .drawSetup:
                    InterviewDrawSetupScreen(model: model) { count in
                        model.draw(count: count)
                        let ids = model.drawn.map(\.id)
                        if !ids.isEmpty {
                            path.append(.practiceDraw(questionIds: ids, index: 0))
                        }
                    }
                case .practiceSingle(let questionId):
                    if let q = model.questions.first(where: { $0.id == questionId }) {
                        let text = q.text(model.locale)
                        InterviewStepPracticeScreen(
                            model: model,
                            title: String(localized: "interview.bank"),
                            questionText: text.question,
                            answerText: text.answer,
                            questionId: q.id,
                            showNext: false,
                            onExit: { path.append(.celebration) }
                        )
                    }
                case .practiceDraw(let ids, let index):
                    if index < ids.count, let q = model.questions.first(where: { $0.id == ids[index] }) {
                        let text = q.text(model.locale)
                        InterviewStepPracticeScreen(
                            model: model,
                            title: "\(index + 1) / \(ids.count)",
                            questionText: text.question,
                            answerText: text.answer,
                            questionId: q.id,
                            showNext: index + 1 < ids.count,
                            onExit: {
                                if index + 1 < ids.count {
                                    path.removeLast()
                                    path.append(.practiceDraw(questionIds: ids, index: index + 1))
                                } else {
                                    path.append(.celebration)
                                }
                            }
                        )
                    }
                case .practiceScenario(let scenarioId, let index):
                    if let scenario = model.scenarios.first(where: { $0.id == scenarioId }),
                       index < scenario.pairs.count {
                        let pair = scenario.pairs[index]
                        InterviewStepPracticeScreen(
                            model: model,
                            title: "\(scenario.name) • \(index + 1)/\(scenario.pairs.count)",
                            questionText: pair.question,
                            answerText: pair.answer,
                            questionId: nil,
                            showNext: index + 1 < scenario.pairs.count,
                            onExit: {
                                if index + 1 < scenario.pairs.count {
                                    path.removeLast()
                                    path.append(.practiceScenario(scenarioId: scenarioId, index: index + 1))
                                } else {
                                    path.append(.celebration)
                                }
                            }
                        )
                    }
                case .celebration:
                    InterviewCelebrationScreen(model: model) {
                        path.removeAll()
                    }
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
        }
    }
}

// MARK: - 1. Màn Home (đồng bộ InterviewHome Android)

@MainActor
private struct InterviewHomeScreen: View {
    @Bindable var model: InterviewPracticeModel
    let onPickMode: () -> Void
    let onDrawMode: () -> Void
    let onScenario: (InterviewScenario) -> Void
    let onAddScenario: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 14) {
                    OwlMascotView(mood: .happy, size: 78)
                    Text("interview.subtitle")
                        .font(.headline)
                        .foregroundStyle(.primary)
                }
                .padding(.top, 6)

                if model.questions.isEmpty {
                    Text("interview.empty")
                        .foregroundStyle(.secondary)
                } else {
                    modeCard(
                        icon: "💬",
                        title: String(localized: "interview.bank"),
                        subtitle: "\(model.questions.count) câu hỏi theo cấp độ & ngôn ngữ",
                        colors: [interviewPinkStart, interviewPinkEnd],
                        action: onPickMode
                    )
                    modeCard(
                        icon: "🎲",
                        title: String(localized: "interview.draw"),
                        subtitle: "Bốc ngẫu nhiên 1–3 câu để bé luyện tập",
                        colors: [interviewPinkEnd, interviewPinkDeep],
                        action: onDrawMode
                    )
                }

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("interview.scenarios")
                            .font(.headline)
                        Spacer(minLength: 8)
                        Button(action: onAddScenario) {
                            Label(String(localized: "interview.newScenario"), systemImage: "plus")
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    ForEach(model.scenarios) { scenario in
                        Button {
                            onScenario(scenario)
                        } label: {
                            HStack(spacing: 12) {
                                Text("📋").font(.title2)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(scenario.name)
                                        .font(.subheadline.bold())
                                        .foregroundStyle(.primary)
                                    Text("\(scenario.pairs.count) \(String(localized: "interview.pairs")) • \(scenario.locale == localeEn ? "🇬🇧" : "🇻🇳")")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .foregroundStyle(.secondary)
                            }
                            .padding()
                            .background(Color.purple.opacity(0.10), in: RoundedRectangle(cornerRadius: 18))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 6)
            }
            .padding()
        }
    }

    private func modeCard(icon: String, title: String, subtitle: String, colors: [Color], action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Text(icon).font(.system(size: 40))
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.title3.bold())
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.9))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.headline)
                    .foregroundStyle(.white.opacity(0.85))
            }
            .padding(20)
            .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
            .background(
                LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: 24)
            )
            .shadow(color: colors.last?.opacity(0.25) ?? .clear, radius: 6, y: 3)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 2. Màn Chọn câu hỏi (đồng bộ InterviewPicker Android — bấm thẻ mở màn luyện riêng)

@MainActor
private struct InterviewPickerScreen: View {
    @Bindable var model: InterviewPracticeModel
    let onSelect: (InterviewQuestion) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        filterChip(title: "🇻🇳", selected: model.locale == localeVi) { model.locale = localeVi }
                        filterChip(title: "🇬🇧", selected: model.locale == localeEn) { model.locale = localeEn }
                        Divider().frame(height: 24)
                        filterChip(title: String(localized: "interview.allLevels"), selected: model.levelFilter == nil) {
                            model.levelFilter = nil
                        }
                        ForEach(model.levels, id: \.self) { level in
                            filterChip(title: interviewLevelStars(level), selected: model.levelFilter == level) {
                                model.levelFilter = level
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }

                ForEach(Array(model.visibleQuestions.enumerated()), id: \.element.id) { index, question in
                    let text = question.text(model.locale)
                    let palette = InterviewPastelPalette.forIndex(index)
                    let topicIcon = interviewTopicIcon(questionText: text.question, level: question.level)
                    Button {
                        onSelect(question)
                    } label: {
                        HStack(spacing: 14) {
                            Text(topicIcon)
                                .font(.title2)
                                .frame(width: 48, height: 48)
                                .background(palette.badgeBg, in: Circle())
                                .overlay(Circle().stroke(palette.border, lineWidth: 1.5))
                            VStack(alignment: .leading, spacing: 6) {
                                Text(interviewLevelStars(question.level))
                                    .font(.caption2.bold())
                                    .foregroundStyle(palette.accent)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(palette.badgeBg, in: Capsule())
                                Text(text.question)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(interviewLightCardInk)
                                    .multilineTextAlignment(.leading)
                            }
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right")
                                .font(.footnote.bold())
                                .foregroundStyle(palette.accent.opacity(0.75))
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(palette.container, in: RoundedRectangle(cornerRadius: 22))
                        .overlay(RoundedRectangle(cornerRadius: 22).stroke(palette.border, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
        }
        .navigationTitle(String(localized: "interview.bank"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func filterChip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.bold())
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(selected ? interviewPinkEnd : interviewPinkSoft, in: Capsule())
                .foregroundStyle(selected ? .white : interviewPinkDeep)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 3. Màn Bốc thăm (đồng bộ InterviewDrawSetup Android)

@MainActor
private struct InterviewDrawSetupScreen: View {
    @Bindable var model: InterviewPracticeModel
    @State private var count = 3
    let onStart: (Int) -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                OwlMascotView(mood: .happy, size: 110)
                Text("interview.draw")
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)
                HStack(spacing: 12) {
                    ForEach([1, 2, 3], id: \.self) { n in
                        Button {
                            count = n
                        } label: {
                            Text("\(n)")
                                .font(.title2.bold())
                                .frame(width: 68, height: 68)
                                .background(count == n ? interviewPinkEnd : interviewPinkSoft, in: RoundedRectangle(cornerRadius: 20))
                                .foregroundStyle(count == n ? .white : interviewPinkDeep)
                        }
                        .buttonStyle(.plain)
                    }
                }
                HStack(spacing: 12) {
                    Button { model.locale = localeVi } label: {
                        Text("🇻🇳 Tiếng Việt")
                            .font(.subheadline.bold())
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(model.locale == localeVi ? interviewPinkEnd : interviewPinkSoft, in: Capsule())
                            .foregroundStyle(model.locale == localeVi ? .white : interviewPinkDeep)
                    }
                    .buttonStyle(.plain)
                    Button { model.locale = localeEn } label: {
                        Text("🇬🇧 English")
                            .font(.subheadline.bold())
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(model.locale == localeEn ? interviewPinkEnd : interviewPinkSoft, in: Capsule())
                            .foregroundStyle(model.locale == localeEn ? .white : interviewPinkDeep)
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    onStart(count)
                } label: {
                    Text("🚀 Bắt đầu!")
                        .font(.headline)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(
                            LinearGradient(colors: [interviewPinkStart, interviewPinkEnd], startPoint: .leading, endPoint: .trailing),
                            in: RoundedRectangle(cornerRadius: 20)
                        )
                }
                .buttonStyle(.plain)
                .padding(.top, 8)
            }
            .frame(maxWidth: .infinity)
            .padding(24)
        }
        .navigationTitle(String(localized: "interview.draw"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 4. Màn Luyện từng câu 3 bước (đồng bộ PracticeCard Android)

@MainActor
private struct InterviewStepPracticeScreen: View {
    @Bindable var model: InterviewPracticeModel
    let title: String
    let questionText: String
    let answerText: String
    let questionId: String?
    let showNext: Bool
    let onExit: () -> Void

    @State private var step: InterviewStep = .listenQuestion
    @State private var hintShown = false
    @State private var hasRecorded = false

    private var owlMood: OwlMood {
        if model.isRecording { return .listening }
        if hasRecorded && !model.isRecording { return .cheering }
        if model.isSpeaking { return .speaking }
        return step == .yourTurn ? .thinking : .happy
    }

    var body: some View {
        ZStack {
            ScrollView {
                VStack(spacing: 18) {
                    HStack(spacing: 8) {
                        stepPill(.listenQuestion, number: "1", label: "Nghe hỏi")
                        stepPill(.listenSample, number: "2", label: "Cú mẫu")
                        stepPill(.yourTurn, number: "3", label: "Lượt con")
                    }

                    HStack(alignment: .top, spacing: 12) {
                        OwlMascotView(mood: owlMood, size: 78)
                        VStack(alignment: .leading, spacing: 8) {
                            Text(questionText)
                                .font(.title3.bold())
                                .foregroundStyle(interviewLightCardInk)
                            if step != .listenQuestion {
                                Button {
                                    model.speak(questionText, questionId: questionId, isAnswer: false)
                                } label: {
                                    Label(String(localized: "interview.speakQuestion"), systemImage: "speaker.wave.2.fill")
                                        .font(.caption.bold())
                                }
                                .tint(interviewPinkEnd)
                                .disabled(model.isRecording)
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(interviewPinkBubble, in: RoundedRectangle(cornerRadius: 22))
                        .overlay(RoundedRectangle(cornerRadius: 22).stroke(interviewPinkBorder, lineWidth: 1.5))
                    }

                    switch step {
                    case .listenQuestion:
                        primaryButton("👂 Nghe câu hỏi") {
                            model.speak(questionText, questionId: questionId, isAnswer: false)
                        }
                        secondaryButton("🦉 Nghe Cú trả lời mẫu") {
                            step = .listenSample
                            model.speak(answerText, questionId: questionId, isAnswer: true)
                        }
                    case .listenSample:
                        primaryButton("🎤 Lượt của con") {
                            step = .yourTurn
                            hintShown = false
                            model.stopSpeaking()
                        }
                        secondaryButton("🦉 Nghe lại Cú trả lời mẫu") {
                            model.speak(answerText, questionId: questionId, isAnswer: true)
                        }
                    case .yourTurn:
                        Text("Đến lượt con trả lời rồi nhé!")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)

                        Button {
                            if model.isRecording {
                                model.stopRecording()
                                hasRecorded = true
                            } else {
                                hasRecorded = false
                                Task { _ = await model.startRecording() }
                            }
                        } label: {
                            ZStack {
                                Circle()
                                    .fill((model.isRecording ? Color.red : interviewPinkEnd).opacity(0.18))
                                    .frame(width: 112, height: 112)
                                Circle()
                                    .fill(model.isRecording ? Color.red : interviewPinkEnd)
                                    .frame(width: 88, height: 88)
                                Image(systemName: model.isRecording ? "stop.fill" : "mic.fill")
                                    .font(.system(size: 34, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                        }
                        .buttonStyle(.plain)
                        .padding(.vertical, 4)

                        Text(model.isRecording ? String(localized: "interview.stop") : String(localized: "interview.record"))
                            .font(.subheadline.bold())
                            .foregroundStyle(model.isRecording ? .red : interviewPinkStart)

                        if hasRecorded && !model.isRecording && !model.praise.isEmpty {
                            Text(model.praise)
                                .font(.headline)
                                .foregroundStyle(interviewPinkDeep)
                                .multilineTextAlignment(.center)
                                .padding(14)
                                .frame(maxWidth: .infinity)
                                .background(interviewPinkSoft, in: RoundedRectangle(cornerRadius: 18))
                                .overlay(RoundedRectangle(cornerRadius: 18).stroke(interviewPinkBorder, lineWidth: 1.5))
                        }

                        if hasRecorded && !model.isRecording && model.lastRecordingURL != nil {
                            HStack(spacing: 12) {
                                Button {
                                    model.stopSpeaking()
                                    model.playLastRecording()
                                } label: {
                                    Text("🔊 Nghe lại")
                                        .font(.headline)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)
                                        .padding(.horizontal, 8)
                                        .foregroundStyle(.white)
                                        .frame(maxWidth: .infinity, minHeight: 52)
                                        .background(interviewPinkEnd, in: RoundedRectangle(cornerRadius: 18))
                                }
                                .buttonStyle(.plain)
                                Button {
                                    hasRecorded = false
                                    model.praise = ""
                                } label: {
                                    Text("🔁 Thử lại")
                                        .font(.headline)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)
                                        .padding(.horizontal, 8)
                                        .foregroundStyle(interviewPinkStart)
                                        .frame(maxWidth: .infinity, minHeight: 52)
                                        .overlay(RoundedRectangle(cornerRadius: 18).stroke(interviewPinkBorder, lineWidth: 1.5))
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        if !hintShown {
                            secondaryButton("💡 Gợi ý câu trả lời") {
                                hintShown = true
                                model.speak(answerText, questionId: questionId, isAnswer: true)
                            }
                            .disabled(model.isRecording)
                        } else {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Câu trả lời mẫu:")
                                    .font(.caption.bold())
                                    .foregroundStyle(interviewPinkDeep)
                                Text(answerText)
                                    .font(.body)
                                    .foregroundStyle(interviewLightCardInk)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(interviewPinkSoft, in: RoundedRectangle(cornerRadius: 16))
                            .overlay(RoundedRectangle(cornerRadius: 16).stroke(interviewPinkBorder, lineWidth: 1.2))
                        }
                    }

                    if step == .yourTurn && hasRecorded && !model.isRecording {
                        primaryButton(showNext ? "Câu tiếp theo ➡️" : "Hoàn thành 🎉") {
                            model.stopSpeaking()
                            onExit()
                        }
                    } else {
                        secondaryButton(showNext ? "Câu tiếp theo" : "Hoàn thành") {
                            model.stopSpeaking()
                            onExit()
                        }
                        .disabled(model.isRecording)
                    }
                }
                .padding()
            }

            ConfettiView(active: hasRecorded && !model.isRecording)
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            model.speak(questionText, questionId: questionId, isAnswer: false)
        }
        .onDisappear {
            model.stopSpeaking()
            if model.isRecording { model.stopRecording() }
        }
    }

    private func stepPill(_ target: InterviewStep, number: String, label: String) -> some View {
        let active = step == target
        return Button {
            guard !model.isRecording else { return }
            step = target
            switch target {
            case .listenQuestion:
                model.speak(questionText, questionId: questionId, isAnswer: false)
            case .listenSample:
                model.speak(answerText, questionId: questionId, isAnswer: true)
            case .yourTurn:
                hintShown = false
                model.stopSpeaking()
            }
        } label: {
            Text("\(number). \(label)")
                .font(.caption.bold())
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(active ? interviewPinkEnd : interviewPinkSoft, in: Capsule())
                .foregroundStyle(active ? .white : interviewPinkDeep)
        }
        .buttonStyle(.plain)
    }

    private func primaryButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .padding(.horizontal, 14)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(
                    LinearGradient(colors: [interviewPinkStart, interviewPinkEnd], startPoint: .leading, endPoint: .trailing),
                    in: RoundedRectangle(cornerRadius: 20)
                )
        }
        .buttonStyle(.plain)
    }

    private func secondaryButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .padding(.horizontal, 14)
                .foregroundStyle(interviewPinkStart)
                .frame(maxWidth: .infinity, minHeight: 52)
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(interviewPinkBorder, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 5. Màn ăn mừng cuối (đồng bộ InterviewCelebration Android)

@MainActor
private struct InterviewCelebrationScreen: View {
    @Bindable var model: InterviewPracticeModel
    let onBackHome: () -> Void

    var body: some View {
        ZStack {
            ConfettiView(active: true)
            VStack(spacing: 18) {
                Spacer()
                Text("🎉 ⭐ 🎉").font(.system(size: 40))
                OwlMascotView(mood: .cheering, size: 150)
                Text(String(localized: "interview.celebration"))
                    .font(.largeTitle.bold())
                    .foregroundStyle(interviewPinkStart)
                    .multilineTextAlignment(.center)
                if !model.praise.isEmpty {
                    Text(model.praise)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                Spacer()
                Button(action: onBackHome) {
                    Text("Quay lại luyện tập 🦉")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(
                            LinearGradient(colors: [interviewPinkStart, interviewPinkEnd], startPoint: .leading, endPoint: .trailing),
                            in: RoundedRectangle(cornerRadius: 20)
                        )
                }
                .buttonStyle(.plain)
            }
            .padding(28)
        }
        .navigationBarBackButtonHidden(true)
        .onAppear {
            model.celebrate()
        }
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
