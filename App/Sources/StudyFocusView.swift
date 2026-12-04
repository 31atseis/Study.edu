import DesignSystem
import ProblemEngine
import Review
import StudyCore
import SwiftUI
#if os(iOS)
@preconcurrency import UserNotifications
#endif

struct StudyFocusView: View {
    let store: StudyStore
    let close: () -> Void
    @Environment(\.scenePhase) private var scene
    @State private var habits = StudyHabits(completions: [], now: Date())
    @State private var topics: [TopicScore] = []
    @State private var upcoming: [ExamGoal] = []
    @State private var goal = 30
    @State private var failure = ""

    private static let goalKey = "daily-xp-goal.v1"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
                HStack {
                    Text("Учебный план").font(StudyTheme.sectionTitle).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button("Готово", action: close)
                }
                .studySectionHeader(tint: .coral)
                StudyCard(tint: .violet) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("\(habits.todayXP) из \(goal) XP сегодня").font(StudyTheme.cardTitle)
                        StudyProgressBar(value: Double(min(habits.todayXP, goal)), total: Double(goal))
                            .accessibilityLabel("Прогресс дневной цели")
                        Text("Серия: \(habits.streak) дн. · Всего: \(habits.xp) XP")
                        Stepper("Дневная цель: \(goal) XP", value: Binding(get: { goal }, set: saveGoal), in: 5...200, step: 5)
                    }
                }
                StudyFocusTimer(store: store, initiallyExpanded: true)

                if !upcoming.isEmpty {
                    StudyCard(tint: .sky) {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Предстоящие темы экзаменов").font(StudyTheme.cardTitle)
                                .accessibilityAddTraits(.isHeader)
                            ForEach(upcoming) { item in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.topic).font(.headline)
                                    Text(item.subject.title).font(.subheadline)
                                    Text(item.date, style: .date).font(.caption).foregroundColor(.secondary)
                                }
                            }
                        }
                    }
                }

                if !topics.isEmpty {
                    Text("Прогресс по темам").font(StudyTheme.cardTitle).accessibilityAddTraits(.isHeader)
                    ForEach(topics) { topic in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(topic.name).font(.headline)
                            StudyProgressBar(value: Double(topic.correct), total: Double(topic.total))
                                .accessibilityLabel("Верных решений: \(topic.correct) из \(topic.total)")
                            Text("Верно: \(topic.correct) из \(topic.total)").font(.caption).foregroundColor(.secondary)
                        }
                    }
                }
                if !failure.isEmpty { Text(failure).font(.caption).foregroundColor(.secondary) }
            }
            .padding(StudyTheme.cardPadding)
        }
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 490)
        #endif
        .onAppear(perform: load)
        .onChange(of: scene) { if $0 == .active { load() } }
    }

    private func load() {
        do {
            goal = min(200, max(5, try store.feature(Self.goalKey, default: 30)))
            let legacy = try store.feature(PracticeProgress.legacyHistoryKey, default: [ProblemAttempt]())
            let progress = try store.feature(PracticeProgress.key, default: PracticeProgress(history: legacy))
            upcoming = progress.exams.filter { $0.date >= Calendar.current.startOfDay(for: Date()) }
                .sorted { $0.date < $1.date }
            let bank = try store.feature(ProblemBankView.storageKey, default: QuestionBank())
            let completed = progress.history.filter { $0.correct != nil }
            let practiceXP: [(Date, Int)] = completed.map { attempt in
                (attempt.issuedAt.addingTimeInterval(Double(attempt.seconds ?? 0)),
                 attempt.correct == true ? max(5, 10 - attempt.hints) : 2)
            }
            let bankXP: [(Date, Int)] = bank.attempts.compactMap { attempt in
                guard let result = attempt.result else { return nil }
                let points = result == .solved ? 10 : result == .assisted ? 5 : 2
                return (attempt.issuedAt.addingTimeInterval(Double(attempt.seconds ?? 0)), points)
            }
            habits = StudyHabits(completions: practiceXP + bankXP, now: Date())
            let names = Dictionary(uniqueKeysWithValues: StudyProblemCatalog.templates.map { ($0.id, $0.subject.title) })
            let grouped = Dictionary(grouping: completed) { attempt in
                [names[attempt.templateID], attempt.topic].compactMap { $0 }.joined(separator: " · ")
            }
            topics = grouped.map { name, attempts in
                TopicScore(name: name, correct: attempts.filter { $0.correct == true }.count, total: attempts.count)
            }.sorted { $0.name < $1.name }
            failure = ""
        } catch { failure = error.localizedDescription }
    }

    private func saveGoal(_ value: Int) {
        do {
            try store.updateFeature(Self.goalKey, default: 30) { $0 = value }
            goal = value
            failure = ""
        } catch { failure = error.localizedDescription }
    }

    private struct TopicScore: Identifiable {
        let name: String
        let correct: Int
        let total: Int
        var id: String { name }
    }
}

struct StudyFocusTimer: View {
    private static let key = "focus-session.v1"
    private static let changed = Notification.Name("Study.focusSessionChanged")

    let store: StudyStore
    @State private var expanded: Bool
    @State private var session = FocusSession()
    @State private var minutes = 25
    @State private var now = Date()
    @State private var failure = ""
    @Environment(\.scenePhase) private var scene

    init(store: StudyStore, initiallyExpanded: Bool = false) {
        self.store = store
        _expanded = State(initialValue: initiallyExpanded)
    }

    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 8) {
                if !running && session.pausedSeconds == nil {
                    HStack {
                        Button("Учёба 25 мин") { minutes = 25 }
                        Button("Пауза 5 мин") { minutes = 5 }
                    }
                    Stepper("Интервал: \(minutes) мин", value: $minutes, in: 1...90)
                }
                HStack {
                    if running {
                        Button("Приостановить") { change { $0.pause(at: $1) } }
                    } else {
                        Button(session.pausedSeconds != nil ? "Продолжить" : "Старт") {
                            change { state, date in
                                state.start(seconds: state.pausedSeconds ?? minutes * 60, at: date)
                            }
                        }
                    }
                    Button("Сбросить") { change { state, _ in state = FocusSession() } }
                        .disabled(session.deadline == nil && session.pausedSeconds == nil)
                }
                if !failure.isEmpty { Text(failure).font(.caption).foregroundColor(.secondary) }
            }
            .padding(.top, 6)
        } label: {
            HStack {
                Label("Учебный таймер", systemImage: "timer")
                Spacer()
                if session.deadline != nil || session.pausedSeconds != nil {
                    Text(session.deadline != nil && remaining == 0 ? "Завершён" :
                        String(format: "%02d:%02d", remaining / 60, remaining % 60))
                        .font(.system(.body, design: .monospaced))
                        .accessibilityLabel(remaining == 0 ? "Интервал завершён" : "Осталось \(remaining) секунд")
                }
            }
        }
        .onAppear(perform: load)
        .onChange(of: scene) { if $0 == .active { load() } }
        .onReceive(NotificationCenter.default.publisher(for: Self.changed)) { _ in load() }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { tick in
            if running { now = tick }
        }
    }

    private var remaining: Int { session.remaining(at: now) }
    private var running: Bool { session.deadline != nil && remaining > 0 }

    private func load() {
        now = Date()
        do { session = try store.feature(Self.key, default: FocusSession()) }
        catch { failure = error.localizedDescription }
    }

    private func change(_ operation: (inout FocusSession, Date) -> Void) {
        let timestamp = Date()
        do {
            session = try store.updateFeature(Self.key, default: FocusSession()) {
                operation(&$0, timestamp)
                return $0
            }
            now = timestamp
            failure = ""
            #if os(iOS)
            synchronizeNotification()
            #endif
            NotificationCenter.default.post(name: Self.changed, object: nil)
        } catch { failure = error.localizedDescription }
    }

    #if os(iOS)
    private func synchronizeNotification() {
        let deadline = session.deadline
        let center = UNUserNotificationCenter.current()
        let id = "study.focus"
        center.removePendingNotificationRequests(withIdentifiers: [id])
        guard let deadline, deadline.timeIntervalSinceNow > 0 else { return }
        center.requestAuthorization(options: [.alert, .sound]) { granted, error in
            DispatchQueue.main.async {
                let latest = try? store.feature(Self.key, default: FocusSession())
                guard latest?.deadline == deadline, deadline.timeIntervalSinceNow > 0 else { return }
                if let error { failure = error.localizedDescription; return }
                guard granted else { failure = "Уведомления отключены в настройках iOS."; return }

                let content = UNMutableNotificationContent()
                content.title = "Учебный интервал завершён"
                content.sound = .default
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, deadline.timeIntervalSinceNow), repeats: false)
                center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger)) { error in
                    if let error { DispatchQueue.main.async { failure = error.localizedDescription } }
                }
            }
        }
    }
    #endif
}
