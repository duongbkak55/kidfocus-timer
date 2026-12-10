// InterviewPracticeView — luyện phỏng vấn native (phần offline của I6):
// - Ngân hàng câu hỏi từ bundle www/interview-questions.json qua InterviewQuestionBank
// - Đọc câu hỏi bằng AVSpeechSynthesizer (vi-VN / en-US)
// - Ghi âm câu trả lời bằng AVAudioRecorder + phát lại bằng AVAudioPlayer (AVAudioSession)
// - Kịch bản của phụ huynh lưu bằng InterviewScenarioCodec (UserDefaults theo profile)

import AVFoundation
import Combine
import Foundation
import KidFocusCore
import Observation
import SwiftUI

@MainActor
@Observable
final class InterviewPracticeModel {
    var questions: [InterviewQuestion] = []
    var scenarios: [InterviewScenario] = []
    var levelFilter: Int?
    var locale: String
    var drawn: [InterviewQuestion] = []
    var praise = ""
    var lastPraiseIndex: Int?
    var errorMessage: String?

    // Recorder / player state
    var isRecording = false
    var isPlaying = false
    var recordingURL: URL?
    var lastRecordingURL: URL?

    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var store: AppStore

    init(store: AppStore) {
        self.store = store
        self.locale = Locale.current.language.languageCode?.identifier == "en" ? localeEn : localeVi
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
        drawn = InterviewQuestionBank.draw(visibleQuestions, InterviewQuestionBank.maxDraw)
    }

    // MARK: TTS (AVSpeechSynthesizer — port LearningTtsController)

    func speak(_ text: String, isAnswer: Bool = false) {
        guard !text.isEmpty else { return }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: locale == localeEn ? "en-US" : "vi-VN")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        utterance.pitchMultiplier = isAnswer ? 0.9 : 1.0
        synthesizer.speak(utterance)
    }

    func stopSpeaking() {
        synthesizer.stopSpeaking(at: .immediate)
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
            Task {
                while player?.isPlaying == true {
                    try? await Task.sleep(nanoseconds: 200_000_000)
                }
                await MainActor.run { isPlaying = false }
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

@MainActor
struct InterviewPracticeView: View {
    @State private var model: InterviewPracticeModel
    @Environment(\.dismiss) private var dismiss
    @State private var showAnswer: [String: Bool] = [:]
    @State private var showScenarioEditor = false

    init(store: AppStore) {
        _model = State(wrappedValue: InterviewPracticeModel(store: store))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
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
        }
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
            }
            if !model.praise.isEmpty {
                Text(model.praise)
                    .font(.headline)
                    .foregroundStyle(.green)
            }
        }
    }

    private var drawnSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("interview.drawn")
                .font(.headline)
            ForEach(model.drawn) { question in
                QuestionCard(
                    question: question,
                    locale: model.locale,
                    showAnswer: Binding(get: { showAnswer[question.id] ?? false }, set: { showAnswer[question.id] = $0 }),
                    onSpeak: { model.speak(question.text(model.locale).question) },
                    onSpeakAnswer: { model.speak(question.text(model.locale).answer, isAnswer: true) },
                    onPraise: { model.praiseForAnswer() }
                )
            }
        }
    }

    private var questionList: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(String(localized: "interview.bank")): \(model.visibleQuestions.count)")
                .font(.headline)
            ForEach(model.visibleQuestions.prefix(30)) { question in
                QuestionCard(
                    question: question,
                    locale: model.locale,
                    showAnswer: Binding(get: { showAnswer[question.id] ?? false }, set: { showAnswer[question.id] = $0 }),
                    onSpeak: { model.speak(question.text(model.locale).question) },
                    onSpeakAnswer: { model.speak(question.text(model.locale).answer, isAnswer: true) },
                    onPraise: { model.praiseForAnswer() }
                )
            }
        }
    }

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
                .background(.gray.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                .swipeActions {
                    Button(role: .destructive) { model.deleteScenario(scenario.id) } label: {
                        Label(String(localized: "common.delete"), systemImage: "trash")
                    }
                }
            }
        }
    }
}

@MainActor
private struct QuestionCard: View {
    let question: InterviewQuestion
    let locale: String
    @Binding var showAnswer: Bool
    let onSpeak: () -> Void
    let onSpeakAnswer: () -> Void
    let onPraise: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(interviewLevelStars(question.level))
                    .font(.caption)
                Spacer()
                Button { onSpeak() } label: {
                    Label(String(localized: "interview.speakQuestion"), systemImage: "speaker.wave.2")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            Text(question.text(locale).question)
                .font(.subheadline)
            HStack {
                Button { showAnswer.toggle() } label: {
                    Label(
                        showAnswer ? String(localized: "interview.hideAnswer") : String(localized: "interview.showAnswer"),
                        systemImage: showAnswer ? "eye.slash" : "eye"
                    )
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                if showAnswer {
                    Button { onSpeakAnswer() } label: {
                        Label(String(localized: "interview.speakAnswer"), systemImage: "speaker.wave.2.fill")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                Spacer()
                Button { onPraise() } label: {
                    Label(String(localized: "interview.praise"), systemImage: "hand.thumbsup")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            if showAnswer {
                Text(question.text(locale).answer)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
            }
        }
        .padding()
        .background(.blue.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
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
