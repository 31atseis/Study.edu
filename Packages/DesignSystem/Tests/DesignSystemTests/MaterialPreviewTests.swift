import Foundation
import JavaScriptCore
import Testing
@testable import DesignSystem

struct MaterialPreviewTests {
    @Test
    func rendersMarkdownAndLatexFromBundledAssets() throws {
        let context = try javascriptContext()
        let input = #"""
        # Интеграл

        В строке: $\frac{1}{2}$.

        \[
        \int_0^1 x \, dx
        \]

        ```math
        \sqrt{x}
        ```
        """#
        let html = try render(input, in: context)
        #expect(html.contains("<h1>Интеграл</h1>"))
        #expect(html.contains("<mfrac>"))
        #expect(html.contains("<msubsup>") || html.contains("<munderover>"))
        #expect(html.contains("<msqrt>"))
        #expect(!html.contains("<span class=\"math-error\""))
    }

    @Test
    func previewKeepsCodeLiteralAndSuppressesRemoteContent() throws {
        let context = try javascriptContext()
        let input = #"`$x$` ![иллюстрация](https://example.com/image.jpg) <script>alert(1)</script>"#
        let html = try render(input, in: context)
        #expect(html.contains("<code>$x$</code>"))
        #expect(html.contains("иллюстрация"))
        #expect(!html.contains("https://example.com"))
        #expect(!html.contains("<script>"))
        let invalid = try render(#"$\notacommand$"#, in: context)
        #expect(invalid.contains("math-error"))
    }

    private func javascriptContext() throws -> JSContext {
        let page = try #require(MaterialPreviewResources.findPage(in: [Bundle.module.bundleURL]))
        let context = try #require(JSContext())
        for filename in ["katex.min.js", "markdown-it.min.js", "preview.js"] {
            let url = page.deletingLastPathComponent().appendingPathComponent(filename)
            let script = try String(contentsOf: url, encoding: .utf8)
            _ = context.evaluateScript(script)
            #expect(context.exception == nil)
        }
        return context
    }

    private func render(_ input: String, in context: JSContext) throws -> String {
        let render = try #require(context.objectForKeyedSubscript("renderMaterialHTML"))
        let output = try #require(render.call(withArguments: [input]))
        #expect(context.exception == nil)
        return try #require(output.toString())
    }
}
