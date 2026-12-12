import AVFoundation
import DesignSystem
import Ielts
import StudyCore
import SwiftUI
import UniformTypeIdentifiers

struct IeltsView: View {
    private enum Overlay: Identifiable {
        case editor(IeltsSet), bands
        var id: String {
            switch self {
            case let .editor(item): return "editor-" + item.id.uuidString
            case .bands: return "bands"
            }
        }
    }

    private static let bankKey = "ielts-bank.v1"
    private static let attemptKey = "ielts-attempt.v1"
    let store: StudyStore
    let close: () -> Void
    @State private var section = IeltsSection.listening
    @State private var track = IeltsTrack.academic
    @State private var bank: [IeltsSet] = []
    @State private var overlay: Overlay?
    @State private var attempt: IeltsAttempt?
    @State private var index = 0
    @State private var paper = false
    @State private var speakingMinutes = 14
    @State private var raw = 30
    @State private var now = Date()
    @State private var failure = ""
    @State private var importingAudio = false
    @State private var player: AVAudioPlayer?
    @Environment(\.scenePhase) private var scene

    var body: some View {
        VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
            HStack {
                Text("IELTS").font(StudyTheme.sectionTitle).accessibilityAddTraits(.isHeader)
                    .studySectionHeader(tint: .coral)
                Spacer()
                StudyCloseButton(action: close)
            }
            if let attempt {
                practice(attempt)
            } else {
                library
            }
            if !failure.isEmpty { Text(failure).font(.caption).foregroundColor(.secondary) }
        }
        .padding()
        #if os(macOS)
        .frame(minWidth: 650, minHeight: 510)
        #endif
        .onAppear(perform: load)
        .onChange(of: scene) { if $0 == .active { now = Date() } }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { tick in
            if attempt?.finished(at: now) == false { now = tick }
            if attempt?.finished(at: now) == true && player?.isPlaying == true { player?.stop() }
        }
        .onDisappear { player?.stop() }
        .sheet(item: $overlay) { item in
            switch item {
            case let .editor(exercise): IeltsEditor(exercise: exercise, save: save)
            case .bands: bandCalculator
            }
        }
        .fileImporter(isPresented: $importingAudio, allowedContentTypes: [.audio], onCompletion: importAudio)
    }

    private var sets: [IeltsSet] {
        bank.filter { $0.section == section && (section == .speaking || section == .listening || $0.track == track) }
    }

    private var library: some View {
        VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
            Picker("Раздел", selection: $section) {
                ForEach(IeltsSection.allCases) { Text($0.rawValue).tag($0) }
            }
            Picker("Формат", selection: $track) {
                ForEach(IeltsTrack.allCases) { Text($0.rawValue).tag($0) }
            }.pickerStyle(SegmentedPickerStyle())
            if section == .listening {
                Toggle("10 минут на перенос ответов (бумажный формат)", isOn: $paper)
            }
            if section == .speaking {
                StudyStepControl("Минут на Speaking: \(speakingMinutes)", value: $speakingMinutes, in: 11...14)
            }
            Text("Время: \(section.minutes(paperListening: paper, speakingMinutes: speakingMinutes)) мин")
                .font(.caption).foregroundColor(.secondary)
            HStack {
                Button("Добавить набор") { overlay = .editor(IeltsSet(section: section, track: track)) }
                Button("Случайный набор") { if let item = sets.randomElement() { start(item) } }
                    .disabled(sets.isEmpty)
                if section.objective {
                    Button("Перевод баллов") { overlay = .bands }
                }
            }
            if sets.isEmpty {
                Text("Добавь свои вопросы и материалы.").foregroundColor(.secondary)
                Spacer()
            } else {
                List(sets) { item in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(item.title).font(.headline)
                            Text("Заданий: \(item.questions.count)").font(.caption).foregroundColor(.secondary)
                        }
                        Spacer()
                        Button("Править") { overlay = .editor(item) }
                        Button("Начать") { start(item) }
                    }.buttonStyle(BorderlessButtonStyle())
                }
            }
        }
    }

    private func practice(_ item: IeltsAttempt) -> some View {
        let presented = item.exercise.questions[min(index, item.exercise.questions.count - 1)]
        let finished = item.finished(at: now)
        let seconds = item.remaining(at: now)
        let response = item.responses[presented.id] ?? ""
        return VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
            HStack {
                Text(item.exercise.title).font(StudyTheme.cardTitle)
                Spacer()
                Text(finished ? "Завершено" : String(format: "%02d:%02d", seconds / 60, seconds % 60))
                    .font(.system(.body, design: .monospaced))
                    .accessibilityLabel(finished ? "Время истекло или попытка завершена" : "Осталось \(seconds) секунд")
            }
            Picker("Задание", selection: $index) {
                ForEach(item.exercise.questions.indices, id: \.self) { Text(String($0 + 1)).tag($0) }
            }
            if item.exercise.section == .listening && !finished {
                HStack {
                    Button("Прикрепить аудио") { importingAudio = true }
                    Button("Воспроизвести", action: playAudio)
                    Button("Пауза") { player?.pause() }
                }
            }
            let material = item.exercise.material
            let key = presented.acceptedAnswers.joined(separator: " / ")
            MaterialPreview(markdown: (material.isEmpty ? "" : material + "\n\n---\n\n") + presented.prompt +
                (finished ? "\n\n**Мой ответ**\n\n" + (response.isEmpty ? "—" : response) +
                    (key.isEmpty ? "" : "\n\n**Ключ**\n\n" + key) : ""))
                .frame(minHeight: 140)
            if finished {
                if item.exercise.section.objective, item.keyedCount > 0 {
                    Text("Верно: \(item.correct) из \(item.keyedCount) вопросов с ключами")
                    if let band = item.band {
                        Text("Ориентировочный band: \(band, specifier: "%.1f")").font(.headline)
                    }
                }
                Button("К банку") {
                    player?.stop()
                    player = nil
                    mutate { $0 = nil }
                }
            } else {
                TextEditor(text: Binding(get: { attempt?.responses[presented.id] ?? "" }, set: { response in
                    mutate { $0?.record(response, for: presented.id, at: Date()) }
                })).frame(minHeight: 80).border(Color.secondary.opacity(0.3))
                    .accessibilityLabel(item.exercise.section == .speaking ? "Заметки к устному ответу" : "Ответ")
                Button("Завершить") {
                    player?.stop()
                    mutate { $0?.finish() }
                }
            }
        }
    }

    private var bandCalculator: some View {
        VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
            Text("Перевод баллов · \(section.rawValue)").font(StudyTheme.cardTitle)
            StudyStepControl("Верных ответов: \(raw) из 40", value: $raw, in: 0...40)
            if let band = IeltsBands.estimate(raw: raw, section: section, track: track) {
                Text("Ориентировочный band: \(band, specifier: "%.1f")")
            } else {
                Text("Для этого результата в используемой таблице нет значения.")
            }
            List(IeltsBands.rows(section: section, track: track)) { row in
                HStack {
                    Text(row.minimum == row.maximum ? String(row.minimum) : "\(row.minimum)–\(row.maximum)")
                    Spacer()
                    Text("\(row.band, specifier: "%.1f")")
                }
                .accessibilityElement(children: .combine)
            }.frame(minHeight: 225)
            Text("Пороги могут различаться между версиями теста.").font(.caption).foregroundColor(.secondary)
            Button("Готово") { overlay = nil }
        }
        .padding()
        #if os(macOS)
        .frame(minWidth: 420)
        #endif
    }

    private func load() {
        do {
            bank = try store.feature(Self.bankKey, default: [IeltsSet]())
            attempt = try store.feature(Self.attemptKey, default: Optional<IeltsAttempt>.none)
            now = Date()
        } catch { failure = error.localizedDescription }
    }

    private func save(_ item: IeltsSet) throws {
        bank = try store.updateFeature(Self.bankKey, default: [IeltsSet]()) { records in
            if let index = records.firstIndex(where: { $0.id == item.id }) { records[index] = item }
            else { records.append(item) }
            return records
        }
        overlay = nil
    }

    private func start(_ item: IeltsSet) {
        guard let fresh = IeltsAttempt(exercise: item, minutes: item.section.minutes(paperListening: paper,
                                        speakingMinutes: speakingMinutes), now: Date()) else { return }
        player?.stop()
        player = nil
        mutate { if $0 == nil { $0 = fresh } }
        index = 0
    }

    private func mutate(_ operation: (inout IeltsAttempt?) -> Void) {
        do {
            let previous = attempt?.id
            attempt = try store.updateFeature(Self.attemptKey, default: Optional<IeltsAttempt>.none) { current in
                if current?.id == previous { operation(&current) }
                return current
            }
            now = Date()
            failure = ""
        } catch { failure = error.localizedDescription }
    }

    private func audioKey(_ set: IeltsSet) -> String { "ielts-audio.v1." + set.id.uuidString }

    private func importAudio(_ selection: Result<URL, Error>) {
        guard let attempt else { return }
        do {
            let url = try selection.get()
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            let file = try FileHandle(forReadingFrom: url)
            defer { try? file.close() }
            let limit = 25 * 1024 * 1024
            guard let data = try file.read(upToCount: limit + 1), !data.isEmpty, data.count <= limit else {
                failure = "Выбери аудиофайл размером до 25 МБ."
                return
            }
            _ = try AVAudioPlayer(data: data)
            try store.updateFeature(audioKey(attempt.exercise), default: Data()) { $0 = data }
            player?.stop()
            player = nil
            failure = ""
        } catch { failure = error.localizedDescription }
    }

    private func playAudio() {
        guard let attempt, !attempt.finished(at: Date()) else { return }
        do {
            if player == nil {
                let data = try store.feature(audioKey(attempt.exercise), default: Data())
                guard !data.isEmpty else { failure = "Сначала прикрепи аудио для этого набора."; return }
                player = try AVAudioPlayer(data: data)
            }
            failure = player?.play() == true ? "" : "Аудио не удалось запустить."
        } catch { failure = error.localizedDescription }
    }
}

private struct IeltsEditor: View {
    @State private var exercise: IeltsSet
    @State private var prompts: String
    @State private var keys: String
    @State private var failure = ""
    @Environment(\.presentationMode) private var presentation
    let save: (IeltsSet) throws -> Void

    init(exercise: IeltsSet, save: @escaping (IeltsSet) throws -> Void) {
        _exercise = State(initialValue: exercise)
        _prompts = State(initialValue: exercise.questions.map(\.prompt).joined(separator: "\n"))
        _keys = State(initialValue: exercise.questions.map { $0.acceptedAnswers.joined(separator: "|") }.joined(separator: "\n"))
        self.save = save
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 10) {
                Text(exercise.section.rawValue).font(StudyTheme.cardTitle)
                TextField("Название набора", text: $exercise.title).textFieldStyle(RoundedBorderTextFieldStyle())
                editor(exercise.section == .reading ? "Текст для чтения" : "Материал или инструкция", $exercise.material)
                editor("Вопросы — по одному на строку", $prompts)
                if exercise.section.objective {
                    editor("Ключи по строкам. Варианты одного ответа через |", $keys)
                }
                if !failure.isEmpty { Text(failure).font(.caption).foregroundColor(.secondary) }
                HStack {
                    Button("Отмена") { presentation.wrappedValue.dismiss() }
                    Spacer()
                    Button("Сохранить", action: commit)
                }
            }.padding()
        }
        #if os(macOS)
        .frame(minWidth: 530, minHeight: 470)
        #endif
    }

    private func editor(_ label: String, _ text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(.headline)
            TextEditor(text: text).frame(minHeight: 85).border(Color.secondary.opacity(0.35))
                .accessibilityLabel(label)
        }
    }

    private func commit() {
        let rows = prompts.components(separatedBy: .newlines)
        let answerRows = keys.components(separatedBy: .newlines)
        var item = exercise
        item.questions = rows.enumerated().compactMap { index, text in
            let prompt = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !prompt.isEmpty else { return nil }
            let answers = exercise.section.objective && answerRows.indices.contains(index)
                ? answerRows[index].split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                : []
            return IeltsQuestion(prompt: prompt, acceptedAnswers: answers)
        }
        guard item.isValid else {
            failure = "Проверь название и количество вопросов: до 40 для Listening и Reading, до 2 для Writing и до 3 для Speaking."
            return
        }
        do { try save(item) } catch { failure = error.localizedDescription }
    }
}

struct SubjectAudioView: View {
    private struct Track: Codable, Identifiable {
        let id: UUID
        let name: String
        let data: Data
    }

    let store: StudyStore
    let subject: Subject
    let close: () -> Void
    @State private var names: [UUID: String] = [:]
    @State private var importing = false
    @State private var player: AVAudioPlayer?
    @State private var message = ""
    private var key: String { "subject-audio.v1." + subject.id.uuidString }

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Text("Аудирование · " + subject.name).font(.headline)
                Spacer()
                StudyCloseButton(action: close)
            }
            Button("Добавить аудиофайл") { importing = true }
            if names.isEmpty { Text("Выбери запись для аудирования размером до 25 МБ.") }
            List(names.keys.sorted { (names[$0] ?? "") < (names[$1] ?? "") }, id: \.self) { id in
                Button { play(id) } label: { Label(names[id] ?? "", systemImage: "play.circle") }
            }
            if player != nil {
                Button("Остановить") { player?.stop(); player = nil }
            }
            if !message.isEmpty { Text(message).font(.caption) }
        }
        .padding()
        .onAppear {
            do { names = try store.feature(key, default: [Track]()).reduce(into: [:]) { $0[$1.id] = $1.name } }
            catch { message = error.localizedDescription }
        }
        .onDisappear { player?.stop() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio]) { result in
            do {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let handle = try FileHandle(forReadingFrom: url)
                defer { try? handle.close() }
                let limit = 25 * 1024 * 1024
                guard let data = try handle.read(upToCount: limit + 1), !data.isEmpty, data.count <= limit else {
                    message = "Выбери непустой аудиофайл размером до 25 МБ."
                    return
                }
                _ = try AVAudioPlayer(data: data)
                let track = Track(id: UUID(), name: url.lastPathComponent, data: data)
                try store.updateFeature(key, default: [Track]()) { $0.append(track) }
                names[track.id] = track.name
                message = ""
            } catch { message = error.localizedDescription }
        }
    }

    private func play(_ id: UUID) {
        do {
            let tracks = try store.feature(key, default: [Track]())
            guard let track = tracks.first(where: { $0.id == id }) else { return }
            player?.stop()
            player = try AVAudioPlayer(data: track.data)
            message = player?.play() == true ? "" : "Не удалось воспроизвести запись."
        } catch { message = error.localizedDescription }
    }
}
