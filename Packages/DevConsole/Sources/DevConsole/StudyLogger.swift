import Foundation
import StudyCore
import os

public enum StudyLogCategory: String {
    case lifecycle, subjects, storage, importing, console
}

public enum StudyLogLevel: String {
    case debug, info, warning, error

    private var systemLevel: OSLogType {
        switch self {
        case .debug: return .debug
        case .info: return .info
        case .warning: return .default
        case .error: return .error
        }
    }

    fileprivate func write(_ message: String, to logger: Logger) {
        logger.log(level: systemLevel, "\(message, privacy: .private)")
    }
}

public struct StudyLogger {
    private static let subsystem = "app.study.local"
    private let store: (any StudyEventStore)?

    public init(store: (any StudyEventStore)? = nil) {
        self.store = store
    }

    public func record(
        category: StudyLogCategory,
        level: StudyLogLevel = .info,
        message: String,
        details: [String: String] = [:]
    ) {
        let logger = Logger(subsystem: Self.subsystem, category: category.rawValue)
        level.write(message, to: logger)

        do {
            try store?.appendEvent(StudyEvent(
                category: category.rawValue,
                level: level.rawValue,
                message: message,
                details: details
            ))
        } catch {
            let storageLog = Logger(subsystem: Self.subsystem, category: StudyLogCategory.storage.rawValue)
            storageLog.error("Не удалось записать событие: \(error.localizedDescription, privacy: .private)")
        }
    }
}
