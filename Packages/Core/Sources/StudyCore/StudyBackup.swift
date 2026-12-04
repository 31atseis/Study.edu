import CoreData
import CryptoKit

enum StudyBackupError: LocalizedError {
    case invalidArchive
    case localDatabaseChanged

    var errorDescription: String? {
        switch self {
        case .invalidArchive: return "Резервная копия повреждена или её формат не поддерживается."
        case .localDatabaseChanged: return "Локальная база изменилась. Сравните версии заново."
        }
    }
}

struct StudyBackupEnvelope: Codable {
    typealias Tables = [String: [[String: StudyBackupValue]]]

    let version: Int
    let payload: Data
    let checksum: Data

    init(payload: Data) {
        version = 1
        self.payload = payload
        checksum = Data(SHA256.hash(data: payload))
    }

    func validatedTables() throws -> Tables {
        guard version == 1, checksum == Data(SHA256.hash(data: payload)) else {
            throw StudyBackupError.invalidArchive
        }
        return try JSONDecoder().decode(Tables.self, from: payload)
    }
}

enum StudyBackupValue: Codable, Hashable {
    case text(String)
    case integer(Int64)
    case identifier(UUID)
    case date(Date)
    case binary(Data)

    init(_ value: Any?) throws {
        switch value {
        case let value as String: self = .text(value)
        case let value as NSNumber: self = .integer(value.int64Value)
        case let value as UUID: self = .identifier(value)
        case let value as Date: self = .date(value)
        case let value as Data: self = .binary(value)
        default: throw StudyBackupError.invalidArchive
        }
    }

    var foundationValue: Any {
        switch self {
        case .text(let value): return value
        case .integer(let value): return NSNumber(value: value)
        case .identifier(let value): return value
        case .date(let value): return value
        case .binary(let value): return value
        }
    }

    func matches(_ type: NSAttributeType) -> Bool {
        switch (self, type) {
        case (.text, .stringAttributeType), (.integer, .integer64AttributeType),
             (.identifier, .UUIDAttributeType), (.date, .dateAttributeType),
             (.binary, .binaryDataAttributeType): return true
        default: return false
        }
    }
}
