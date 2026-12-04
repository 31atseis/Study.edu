public struct BilingualText: Equatable {
    public let english: String
    public let russian: String

    public init(_ english: String, _ russian: String) {
        self.english = english
        self.russian = russian
    }

    public func text(russian: Bool) -> String { russian ? self.russian : english }
}

public struct CyberTerm: Identifiable {
    public let id: String
    public let name: BilingualText
    public let definition: BilingualText

    init(_ english: String, _ russian: String, _ definition: BilingualText) {
        id = english
        name = BilingualText(english, russian)
        self.definition = definition
    }
}

public struct CyberLesson: Identifiable {
    public let id: String
    public let title: BilingualText
    public let paragraphs: [BilingualText]
    public let terms: [CyberTerm]

    init(_ id: String, _ title: BilingualText, _ paragraphs: [BilingualText], _ terms: [CyberTerm]) {
        self.id = id
        self.title = title
        self.paragraphs = paragraphs
        self.terms = terms
    }
}

public enum CyberLessons {
    public static let items: [CyberLesson] = [
        CyberLesson("representation", BilingualText("Bytes and encodings", "Байты и кодировки"), [
            BilingualText("A byte is eight bits. For a character such as A, ASCII assigns the numeric value 65. In a hex dump that value appears as 41, and in binary it appears as 01000001. These are three ways to write the same number.",
                          "Байт состоит из восьми битов. В ASCII символу A соответствует число 65. В шестнадцатеричном дампе это 41, а в двоичной записи — 01000001. Это три записи одного числа."),
            BilingualText("Base64 represents bytes with a larger alphabet of printable symbols. URL percent encoding writes selected bytes as a percent sign followed by two hex digits. Decoding restores bytes without the need for a secret.",
                          "Base64 записывает байты с помощью печатных символов. Процентное кодирование URL записывает отдельные байты знаком процента и двумя шестнадцатеричными цифрами. Для декодирования секрет не нужен.")
        ], [
            CyberTerm("Byte", "Байт", BilingualText("A group of eight bits.", "Группа из восьми битов.")),
            CyberTerm("Encoding", "Кодировка", BilingualText("A rule for representing data in another form.", "Правило записи данных в другой форме."))
        ]),
        CyberLesson("ciphers", BilingualText("Classical ciphers", "Классические шифры"), [
            BilingualText("In a Caesar exercise, assign A the value zero and add a fixed shift modulo 26. Vigenère repeats a word to provide different shifts at different positions. A substitution instead gives you an explicit mapping between two alphabets.",
                          "В задаче на шифр Цезаря буква A получает номер 0, а к номеру каждой буквы прибавляется постоянный сдвиг по модулю 26. В шифре Виженера повторяющееся слово задаёт разные сдвиги. При подстановке соответствие между алфавитами задано явно."),
            BilingualText("XOR compares bits and produces one where the bits differ. Applying the same XOR key twice restores the original bits. The exercises provide the key and use short invented messages.",
                          "XOR даёт единицу в тех позициях, где биты различаются. Два применения XOR с одним ключом восстанавливают исходные биты. В упражнениях ключ известен, а сообщения вымышлены.")
        ], [
            CyberTerm("Ciphertext", "Шифртекст", BilingualText("The output of an encryption transformation.", "Результат преобразования при шифровании.")),
            CyberTerm("Modulo", "По модулю", BilingualText("Numbers are identified by their remainder for a fixed divisor.", "Числа сравниваются по остатку при делении на заданный модуль."))
        ]),
        CyberLesson("rsa", BilingualText("Toy RSA arithmetic", "Арифметика учебного RSA"), [
            BilingualText("For a classroom example choose two small distinct primes p and q. Their product is n, and φ(n) is (p−1)(q−1). If e is coprime to φ(n), a number d exists with e·d leaving remainder 1 modulo φ(n).",
                          "Для учебного примера выбирают два разных малых простых числа p и q. Их произведение — n, а φ(n) равно (p−1)(q−1). Если e и φ(n) взаимно просты, существует d, для которого e·d даёт остаток 1 по модулю φ(n)."),
            BilingualText("In these exercises the message is a small integer. Use repeated squaring to evaluate a modular power, reducing after each multiplication. These deliberately small examples illustrate the arithmetic of public-key cryptography.",
                          "В упражнениях сообщение — небольшое целое число. Степень по модулю удобно считать последовательным возведением в квадрат, сокращая результат после каждого умножения. Малые примеры иллюстрируют арифметику криптографии с открытым ключом.")
        ], [
            CyberTerm("Prime", "Простое число", BilingualText("An integer greater than one with exactly two positive divisors.", "Целое число больше единицы с двумя положительными делителями.")),
            CyberTerm("Modular inverse", "Обратный элемент", BilingualText("A value whose product with the given value has remainder one.", "Число, произведение которого на исходное даёт остаток один."))
        ]),
        CyberLesson("networks", BilingualText("IPv4 masks", "Маски IPv4"), [
            BilingualText("IPv4 writes a 32-bit value as four decimal octets. A CIDR suffix such as /26 says that the first 26 bits describe the network prefix.",
                          "В IPv4 32-битное значение записывают четырьмя десятичными октетами. Суффикс CIDR, например /26, означает, что первые 26 битов задают префикс сети."),
            BilingualText("To find the network address, keep the prefix and clear every remaining bit. For a /26 prefix, the last octet falls into blocks of 64. The start of its block is the last octet of the network address.",
                          "Чтобы найти адрес сети, сохраняют префикс и обнуляют остальные биты. Для /26 последний октет разбивается на блоки по 64 значения. Начало этого блока — последний октет адреса сети.")
        ], [
            CyberTerm("Octet", "Октет", BilingualText("An eight-bit group, written from 0 to 255 in IPv4.", "Группа из восьми битов, в IPv4 записывается числом от 0 до 255.")),
            CyberTerm("Network prefix", "Префикс сети", BilingualText("The leading bits shared by the addresses in a network.", "Старшие биты, общие для адресов внутри сети."))
        ]),
        CyberLesson("defense", BilingualText("Reading evidence and setting limits", "Журналы, права и проверка данных"), [
            BilingualText("In a service log, an unusual value should be compared with the context and a known baseline. The sample log exercises state a threshold and ask you to identify the row that crosses it.",
                          "Необычное значение в журнале сервиса сравнивают с контекстом и известным нормальным диапазоном. В учебных журналах задан порог, и нужно найти строку, которая его превышает."),
            BilingualText("A permission mask removes selected read, write, and execute bits from a requested mode. Input validation is another boundary: a program should check that a value meets the allowed format and range before relying on it.",
                          "Маска прав снимает выбранные биты чтения, записи и исполнения с запрошенного режима. Проверка ввода задаёт ещё одну границу: прежде чем использовать значение, программа проверяет его формат и допустимый диапазон."),
            BilingualText("A digest is a fixed-length output. For example, 64 hex digits encode 256 bits. Several algorithms can share an output length, so length alone is insufficient to identify an algorithm.",
                          "Дайджест — выход фиксированной длины. Например, 64 шестнадцатеричные цифры кодируют 256 битов. Разные алгоритмы могут выдавать значения одного размера, поэтому одной длины для идентификации недостаточно.")
        ], [
            CyberTerm("Baseline", "Нормальный диапазон", BilingualText("Expected behavior used for comparison.", "Ожидаемое поведение, с которым сравнивают наблюдения.")),
            CyberTerm("Digest", "Дайджест", BilingualText("The fixed-size output of a hash function.", "Результат хеш-функции фиксированного размера."))
        ])
    ]
}
