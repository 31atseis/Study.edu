import Foundation

public enum MaterialPromptTemplate {
    public static let defaultTemplate: String = {
        guard let url = Bundle.module.url(forResource: "MaterialPrompt", withExtension: "txt"),
              let source = try? String(contentsOf: url, encoding: .utf8) else {
            return "{{subject}} · {{topic}}\n{{text}}\n{{answer}}\n{{solution}}\nОбъясни материал по шагам."
        }
        return source.trimmingCharacters(in: .newlines)
    }()

    private static let placeholders = try? NSRegularExpression(pattern: #"\{\{([a-z]+)\}\}"#)

    public static func render(_ template: String, values: [String: String]) -> String {
        guard let placeholders else { return template }

        let source = template as NSString
        let result = NSMutableString(string: template)
        let range = NSRange(location: 0, length: source.length)
        for match in placeholders.matches(in: template, range: range).reversed() {
            let key = source.substring(with: match.range(at: 1))
            if let value = values[key] {
                result.replaceCharacters(in: match.range, with: value)
            }
        }
        return result as String
    }
}
