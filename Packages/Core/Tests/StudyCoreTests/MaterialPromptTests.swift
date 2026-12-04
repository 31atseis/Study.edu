import Testing
import StudyCore

struct MaterialPromptTests {
    @Test
    func loadsDefaultTemplateAndExpandsOnlyTemplatePlaceholders() {
        let template = MaterialPromptTemplate.defaultTemplate
        #expect(template.contains("Помоги мне разобраться"))
        let prompt = MaterialPromptTemplate.render(
            "{{subject}} / {{text}} / {{unknown}}",
            values: ["subject": "Линейная алгебра", "text": "Матрица {{subject}}"]
        )
        #expect(prompt == "Линейная алгебра / Матрица {{subject}} / {{unknown}}")
    }
}
