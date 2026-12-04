import Foundation
import ProblemEngine

public enum CyberCatalog {
    public static let templates: [any ProblemTemplate] = CyberTemplate.allCases.map { $0 }
}

private enum CyberTemplate: String, CaseIterable, ProblemTemplate {
    case base64, hex, binary, url, caesar, vigenere, xor, substitution, rsa, subnet, logs, permissions, digest

    var id: String { "cyber." + rawValue }
    var subject: ProblemSubject { .cyber }
    var topic: String {
        switch self {
        case .base64: return "Base64"
        case .hex: return "Hex и ASCII"
        case .binary: return "Двоичные байты"
        case .url: return "Кодирование URL"
        case .caesar: return "Шифр Цезаря"
        case .vigenere: return "Шифр Виженера"
        case .xor: return "Операция XOR"
        case .substitution: return "Подстановка"
        case .rsa: return "Учебный RSA"
        case .subnet: return "IPv4 и CIDR"
        case .logs: return "Анализ журнала"
        case .permissions: return "Права доступа"
        case .digest: return "Размеры дайджестов"
        }
    }

    var tags: [String] {
        switch self {
        case .base64, .hex, .binary, .url: return ["encoding"]
        case .caesar, .vigenere, .xor, .substitution, .rsa: return ["cryptography"]
        case .subnet: return ["network"]
        case .logs, .permissions, .digest: return ["defense"]
        }
    }

    func generate(seed: UInt64, difficulty level: Int) -> Problem? {
        guard difficulties.contains(level) else { return nil }
        var random = ProblemRandom(seed: seed)
        let draft: Draft
        switch self {
        case .base64, .hex, .binary, .url: draft = encoding(level, random: &random)
        case .caesar, .vigenere, .xor, .substitution: draft = cipher(level, random: &random)
        case .rsa: draft = rsa(level, random: &random)
        case .subnet: draft = subnet(level, random: &random)
        case .logs: draft = log(level, random: &random)
        case .permissions: draft = permissions(level, random: &random)
        case .digest: draft = digest(level, random: &random)
        }
        let answer = Answer.text(draft.answer, normalize: false)
        return Problem(templateID: id, subject: subject, topic: topic, seed: seed, difficulty: level,
                       statementLaTeX: draft.instruction, answer: answer,
                       hints: draft.hints, solutionSteps: [SolutionStep(draft.explanation),
                       SolutionStep(draft.answer, result: answer)],
                       params: draft.params.merging(["source": draft.source], uniquingKeysWith: { first, _ in first }),
                       skeleton: id + ":" + String(level))
    }

    private func encoding(_ d: Int, random r: inout ProblemRandom) -> Draft {
        let text = letters(4 + d, random: &r)
        let input: String
        let expected: String
        let hint: String
        switch self {
        case .base64:
            input = Data(text.utf8).base64EncodedString()
            expected = text
            hint = "Каждый знак Base64 представляет шесть бит. Знаки = дополняют последнюю группу."
        case .hex:
            input = text.utf8.map { String(format: "%02X", $0) }.joined(separator: " ")
            expected = text
            hint = "Каждая пара шестнадцатеричных цифр даёт один байт ASCII."
        case .binary:
            input = text.utf8.map { byte in
                let digits = String(byte, radix: 2)
                return String(repeating: "0", count: 8 - digits.count) + digits
            }.joined(separator: " ")
            expected = text
            hint = "Преобразуй каждую группу из восьми битов в байт ASCII."
        default:
            let suffix = letters(d, random: &r)
            let symbol = [" ", "+", "?", "#", "/", "%"][r.int(0...5)]
            let escaped = symbol.utf8.map { String(format: "%%%02X", $0) }.joined()
            let split = text.index(text.startIndex, offsetBy: 2)
            input = String(text[..<split]) + escaped + String(text[split...]) + "%3D" + suffix
            expected = String(text[..<split]) + symbol + String(text[split...]) + "=" + suffix
            hint = "Заменяй %HH ровно одним байтом. Обычные символы оставляй без изменений."
        }
        return Draft("Декодируй строку. Сохрани регистр, пробелы и знаки.",
                     input, expected, hint, "После декодирования получаем байты: " + expected.utf8.map(String.init).joined(separator: ", ") + ".",
                     ["length": String(expected.utf8.count)])
    }

    private func cipher(_ d: Int, random r: inout ProblemRandom) -> Draft {
        let plain = letters(d + 4, random: &r)
        let numbers = plain.utf8.map { Int($0) - 65 }
        let shift = r.int(1...25)
        let key = letters(d + 1, random: &r)
        let keyNumbers = key.utf8.map { Int($0) - 65 }
        let input: String
        let hint: String
        let extra: [String: String]
        switch self {
        case .caesar:
            let cipher = ascii(numbers.map { ($0 + shift) % 26 })
            input = "Сдвиг: \(shift)\nШифртекст: \(cipher)"
            hint = "Вычитай заданный сдвиг по модулю 26."
            extra = ["cipher": cipher, "shift": String(shift)]
        case .vigenere:
            let cipher = ascii(numbers.enumerated().map { ($0.element + keyNumbers[$0.offset % keyNumbers.count]) % 26 })
            input = "Ключ: \(key)\nШифртекст: \(cipher)"
            hint = "Повторяй ключ. При нумерации A=0 вычитай ключевой символ по модулю 26."
            extra = ["cipher": cipher, "key": key]
        case .xor:
            let bytes = plain.utf8.enumerated().map { $0.element ^ Array(key.utf8)[$0.offset % key.utf8.count] }
            let hex = bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
            input = "Ключ ASCII: \(key)\nБайты: \(hex)"
            hint = "Повторяй байты ключа. Примени XOR ещё раз и прочитай ASCII."
            extra = ["cipher": hex, "key": key]
        default:
            let alphabet = Array(0..<26).shuffled(using: &r)
            let cipher = ascii(numbers.map { alphabet[$0] })
            input = "ABCDEFGHIJKLMNOPQRSTUVWXYZ\n" + ascii(alphabet) + "\nШифртекст: " + cipher
            hint = "Найди символ шифртекста в нижней строке алфавита и возьми символ над ним."
            extra = ["cipher": cipher, "alphabet": ascii(alphabet)]
        }
        return Draft("Восстанови учебное сообщение. Ответ запиши заглавными латинскими буквами.",
                     input, plain, hint, "Обратное преобразование даёт номера букв при A=0: " + numbers.map(String.init).joined(separator: ", ") + ".", extra)
    }

    private func rsa(_ d: Int, random r: inout ProblemRandom) -> Draft {
        let primes = [11, 13, 17, 19, 23, 29, 31, 37, 41, 43, 47, 53]
        let candidates = Array(primes.prefix(5 + d))
        let p = candidates[r.int(0...(candidates.count - 1))]
        let others = candidates.filter { $0 != p }
        let q = others[r.int(0...(others.count - 1))]
        let n = p * q
        let phi = (p - 1) * (q - 1)
        let feasible = (3..<phi).filter { gcd($0, phi) == 1 }
        let e = feasible[r.int(0...(min(5 + d * 6, feasible.count) - 1))]
        let inverse = (1..<phi).first { (e * $0) % phi == 1 } ?? 0
        let message = r.int(2...(n - 2))
        let encrypted = power(message, e, n)
        let decrypted = power(encrypted, inverse, n)
        let input = "n = \(n)\ne = \(e)\nc = \(encrypted)"
        return Draft("Для этих учебных чисел найди исходное число m. Это игрушечный пример RSA.",
                     input, String(decrypted), "Разложи n, вычисли φ, затем найди d как обратное к e по модулю φ.",
                     "n = \(p) × \(q), φ = \(phi), d = \(inverse). Вычисляем c^d mod n.",
                     ["n": String(n), "e": String(e), "c": String(encrypted)])
    }

    private func subnet(_ d: Int, random r: inout ProblemRandom) -> Draft {
        let octets = [10, r.int(1...254), r.int(1...254), r.int(1...254)]
        let prefix = r.int((27 - d)...(29 - d))
        let original = octets.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        let mask = UInt32.max << (32 - prefix)
        let network = original & mask
        let text = (0..<4).reversed().map { String((network >> ($0 * 8)) & 255) }.joined(separator: ".")
        let input = octets.map(String.init).joined(separator: ".") + "/" + String(prefix)
        return Draft("Для условного IPv4-адреса вычисли адрес сети. Ответ — четыре октета через точки.",
                     input, text, "В маске первые биты префикса равны 1. Остальные биты адреса обнули.",
                     "Оставляем \(prefix) старших битов и обнуляем \(32 - prefix) младших.",
                     ["octets": octets.map(String.init).joined(separator: "."), "prefix": String(prefix)])
    }

    private func log(_ d: Int, random r: inout ProblemRandom) -> Draft {
        let count = d + 4
        let limit = r.int(11...29)
        let bad = r.int(1...count)
        let rows = (1...count).map { row in
            row == bad ? limit + r.int(2...19) : r.int(2...limit)
        }
        let input = rows.enumerated().map { "Строка \($0.offset + 1) | очередь учебного сервиса: \($0.element)" }.joined(separator: "\n")
        return Draft("В вымышленном журнале найди единственную строку выше порога \(limit). Введи её номер.",
                     input, String(bad), "Сравни каждое значение с порогом. Равенство порогу допустимо.",
                     "В строке \(bad) указано \(rows[bad - 1]); остальные значения не превышают \(limit).",
                     ["rows": rows.map(String.init).joined(separator: ","), "limit": String(limit)])
    }

    private func permissions(_ d: Int, random r: inout ProblemRandom) -> Draft {
        let count = d + 2
        let masks = (0..<count).map { _ in r.int(1...7) }
        let values = (0..<count).map { _ in r.int(2...7) }
        let digits = zip(values, masks).map { $0 & (~$1 & 7) }
        let expected = digits.map(String.init).joined(separator: ",")
        let input = ["Исходные цифры: " + values.map(String.init).joined(separator: ","),
                     "Цифры маски: " + masks.map(String.init).joined(separator: ",")].joined(separator: "\n")
        return Draft("Для каждой независимой пары цифр режима и umask вычисли итоговую восьмеричную цифру. Ответ через запятую, без пробелов.",
                     input, expected, "Вес чтения 4, записи 2, исполнения 1. Маска отключает перечисленные биты.",
                     "Для каждой пары применяем AND исходной цифры и дополнения маски: " +
                        zip(values, masks).map { "\($0) AND NOT \($1)" }.joined(separator: "; ") + ".",
                     ["values": values.map(String.init).joined(separator: ","), "masks": masks.map(String.init).joined(separator: ",")])
    }

    private func digest(_ d: Int, random r: inout ProblemRandom) -> Draft {
        let sizes = [224, 256, 384, 512]
        let size = sizes[r.int(0...(sizes.count - 1))]
        let rows = (0..<(d + 2)).map { i in
            let length = i == 0 ? size / 4 : sizes.filter { $0 != size }[r.int(0...2)] / 4
            return (0..<length).map { _ in String(r.int(0...15), radix: 16) }.joined()
        }.shuffled(using: &r)
        let answer = rows.firstIndex { $0.count * 4 == size } ?? 0
        let input = rows.enumerated().map { "\($0.offset + 1): \($0.element)" }.joined(separator: "\n")
        return Draft("Какая строка имеет длину \(size) бит при записи в hex? Из длины можно установить размер, а алгоритм требует дополнительных сведений.",
                     input, String(answer + 1), "Один шестнадцатеричный знак кодирует четыре бита.",
                     "Ищем ровно \(size / 4) шестнадцатеричных знаков.",
                     ["candidateRows": rows.joined(separator: ","), "bits": String(size)])
    }
}

private struct Draft {
    let instruction: String
    let source: String
    let answer: String
    let hints: [String]
    let explanation: String
    let params: [String: String]

    init(_ instruction: String, _ source: String, _ answer: String, _ hint: String, _ explanation: String, _ params: [String: String]) {
        self.instruction = instruction
        self.source = source
        self.answer = answer
        self.hints = ["Прочитай формат ответа и выпиши входные данные.", hint, "Проверь результат обратным действием или прямой подстановкой."]
        self.explanation = explanation
        self.params = params
    }
}

private func letters(_ count: Int, random: inout ProblemRandom) -> String {
    ascii((0..<count).map { _ in random.int(0...25) })
}

private func ascii(_ numbers: [Int]) -> String {
    String(decoding: numbers.map { UInt8($0 + 65) }, as: UTF8.self)
}

private func gcd(_ a: Int, _ b: Int) -> Int {
    var x = a
    var y = b
    while y != 0 { (x, y) = (y, x % y) }
    return x
}

private func power(_ base: Int, _ exponent: Int, _ modulus: Int) -> Int {
    var value = 1
    var factor = base % modulus
    var bits = exponent
    while bits > 0 {
        if bits % 2 == 1 { value = (value * factor) % modulus }
        factor = (factor * factor) % modulus
        bits /= 2
    }
    return value
}
