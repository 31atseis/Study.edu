import DesignSystem
import ProblemEngine
import Review
import StudyCore
import SwiftUI
#if os(iOS)
@preconcurrency import UserNotifications
import UIKit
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
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: StudyTheme.rowSpacing) {
                HStack {
                    Text("Учебный план").font(StudyTheme.sectionTitle).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button("Готово", action: close)
                }
                .studySectionHeader(tint: .coral)
                StudyFocusTimer(store: store, initiallyExpanded: true)

                VStack(alignment: .leading, spacing: 10) {
                    Text("\(habits.todayXP) / \(goal) XP").font(.title2.weight(.bold))
                    StudyProgressBar(value: Double(min(habits.todayXP, goal)), total: Double(goal))
                        .accessibilityLabel("Прогресс дневной цели")
                    Text("Серия: \(habits.streak) дн. · Всего: \(habits.xp) XP")
                        .font(.subheadline).foregroundColor(StudyTheme.muted)
                    StudyStepControl("Дневная цель: \(goal) XP", value: Binding(get: { goal }, set: saveGoal), in: 5...200, step: 5)
                }
                .studySectionHeader(tint: .coral)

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
        .background(StudyTheme.canvas(for: .dark).edgesIgnoringSafeArea(.all))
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

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var countdownSize: CGFloat = 48

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button {
                withAnimation(reduceMotion ? nil : StudyMotion.navigation) { expanded.toggle() }
            } label: {
                HStack {
                    Label("Режим фокуса", systemImage: "timer")
                    Spacer()
                    if !expanded && (running || session.pausedSeconds != nil) {
                        Text(timeText).font(.system(.body, design: .monospaced))
                    }
                    Image(systemName: "chevron.down")
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(StudyPressStyle())
            .accessibilityValue(expanded ? "Развёрнут" : "Свёрнут")

            if expanded {
                HStack(spacing: 17) {
                    ZStack {
                        Circle().stroke(StudyTheme.muted.opacity(0.25), lineWidth: 3)
                        Circle().trim(from: 0, to: progress)
                            .stroke(StudyTheme.accent(for: .dark), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    .frame(width: 56, height: 56)
                    .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 3) {
                        countdown
                            .font(.system(size: countdownSize, weight: .bold, design: .monospaced))
                            .minimumScaleFactor(0.5).lineLimit(1)
                            .accessibilityLabel("Осталось \(displaySeconds) секунд")
                        Text(statusText).font(.caption.weight(.semibold))
                            .foregroundColor(StudyTheme.muted)
                    }
                }
                .animation(reduceMotion ? nil : .linear(duration: 0.6), value: progress)

                if !running && session.pausedSeconds == nil {
                    StudyActionGroup {
                        Button("Учёба · 25 мин") { configure(25, rest: false) }
                        Button("Пауза · 5 мин") { configure(5, rest: true) }
                    }
                    .buttonStyle(StudyPressStyle())
                    StudyStepControl("Интервал: \(minutes) мин", value: $minutes, in: 1...90)
                }
                StudyActionGroup {
                    Button(running ? "Приостановить" : session.pausedSeconds != nil ? "Продолжить" : "Старт") {
                        if running {
                            change { $0.pause(at: $1) }
                        } else {
                            change { state, date in
                                state.start(seconds: state.pausedSeconds ?? minutes * 60, at: date)
                            }
                        }
                    }
                    .buttonStyle(StudyPrimaryAction(progress: running || session.pausedSeconds != nil ? progress : nil))
                    Button("Сбросить") { change { state, _ in state = FocusSession() } }
                        .buttonStyle(StudyPressStyle())
                        .disabled(session.deadline == nil && session.pausedSeconds == nil)
                }
                if !failure.isEmpty { Text(failure).font(.caption).foregroundColor(StudyTheme.muted) }
            }
        }
        .onAppear(perform: load)
        .onChange(of: scene) { if $0 == .active { load() } }
        .onReceive(NotificationCenter.default.publisher(for: Self.changed)) { _ in load() }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { tick in
            if scene == .active && running { now = tick }
        }
    }

    @ViewBuilder
    private var countdown: some View {
        if #available(macOS 14, iOS 17, *), !reduceMotion {
            Text(timeText)
                .contentTransition(.numericText(countsDown: true))
                .animation(.easeOut(duration: 0.24), value: displaySeconds)
        } else {
            Text(timeText)
        }
    }

    @AppStorage("Study.focusRest") private var rest = false
    private var displaySeconds: Int {
        session.deadline == nil && session.pausedSeconds == nil ? minutes * 60 : remaining
    }

    private var timeText: String {
        String(format: "%02d:%02d", displaySeconds / 60, displaySeconds % 60)
    }

    private var progress: Double {
        guard session.deadline != nil || session.pausedSeconds != nil else { return 0 }
        let total = max(remaining, session.intervalSeconds ?? minutes * 60, 1)
        return 1 - Double(remaining) / Double(total)
    }

    private var statusText: String {
        if session.deadline != nil && remaining == 0 { return "Интервал завершён" }
        if session.pausedSeconds != nil { return "На паузе" }
        return rest ? "Отдых" : "Учёба"
    }

    private func configure(_ value: Int, rest: Bool) {
        withAnimation(reduceMotion ? nil : StudyMotion.navigation) {
            self.rest = rest
            minutes = value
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
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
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
