import DesignSystem
import DevConsole
import StudyCore
import SwiftUI

@main
struct StudyApp: App {
    @StateObject private var bootstrap = StudyBootstrap()

    var body: some Scene {
        WindowGroup {
            Group {
                switch bootstrap.state {
                case .loading:
                    ProgressView("Открываем Study")
                case let .ready(store):
                    StudyHomeView(store: store)
                case let .failed(message):
                    VStack(spacing: 16) {
                        Image(systemName: "externaldrive.badge.exclamationmark")
                            .font(.largeTitle)
                            .accessibilityHidden(true)
                        Text("Хранилище недоступно")
                            .font(.title2.weight(.semibold))
                            .accessibilityAddTraits(.isHeader)
                        Text(message)
                            .foregroundColor(.secondary)
                        Button("Повторить", action: bootstrap.open)
                    }
                    .multilineTextAlignment(.center)
                    .padding(24)
                }
            }
            #if os(macOS)
            .frame(minWidth: 720, minHeight: 540)
            #endif
            .studyChrome()
            .onAppear(perform: bootstrap.openIfNeeded)
        }
        #if os(macOS)
        .commands {
            CommandMenu("Study") {
                Button("Консоль разработчика") {
                    NotificationCenter.default.post(name: Notification.Name("Study.openDeveloperConsole"), object: nil)
                }
                .keyboardShortcut("d", modifiers: [.command, .shift])
                .disabled(!bootstrap.isReady)
            }
        }
        #endif
    }
}

private final class StudyBootstrap: ObservableObject {
    enum State {
        case loading
        case ready(StudyStore)
        case failed(String)
    }

    @Published private(set) var state: State = .loading

    var isReady: Bool {
        if case .ready = state { return true }
        return false
    }

    func openIfNeeded() {
        guard case .loading = state else { return }
        open()
    }

    func open() {
        do {
            let store = try StudyStore()
            StudyLogger(store: store).record(category: .lifecycle, message: "Study запущено")
            state = .ready(store)
        } catch {
            StudyLogger().record(
                category: .storage, level: .error, message: "Не удалось открыть хранилище",
                details: ["Ошибка": error.localizedDescription]
            )
            state = .failed(error.localizedDescription)
        }
    }
}
