import DevConsole
import StudyCore
import Testing

struct StudyIntegrationTests {
    @Test
    func creatingAndReorderingSubjectsWithPersistentJournal() throws {
        let store = try StudyStore(inMemory: true)
        let subject = try store.createSubject(SubjectDraft(name: "Экзамен", icon: "book.fill", color: .violet))
        let remainingIDs = try store.subjects().map(\.id).filter { $0 != subject.id }
        try store.reorderSubjects([subject.id] + remainingIDs)
        StudyLogger(store: store).record(category: .subjects, message: "Предмет создан", details: ["ID": subject.id.uuidString])

        #expect(try store.subjects().first == subject)
        #expect(try store.events().first?.details["ID"] == subject.id.uuidString)
    }
}

#if SWIFT_PACKAGE
import Ingest
import Foundation

extension StudyIntegrationTests {
    @Test func reviewRealPages() throws {
        let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Fixtures").standardizedFileURL
        for (name, number) in [("calculus", 28), ("book", 104), ("tickets", 1)] {
            let url = fixtures.appendingPathComponent(name + ".pdf")
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            let page = try MaterialImporter.readPage(data: Data(contentsOf: url), kind: .pdf,
                page: number, filename: name + ".pdf", numberedItemsAreProblems: name != "calculus")
            let subject = UUID()
            var blocks = page.blocks.map { item in
                let region = item.region.map { MaterialRegion(x: $0.minX, y: $0.minY, width: $0.width, height: $0.height) }
                return MaterialBlock(text: item.text, kind: MaterialBlockKind(rawValue: item.kind.rawValue) ?? .text,
                    anchors: [.init(page: number, region: region)], subjectID: subject)
            }
            MaterialBlock.linkImportedProofs(&blocks)
            let index = try #require(blocks.firstIndex { $0.text.contains(name == "calculus" ? "Больцано" : name == "book" ? "232." : "19.") })
            let original = blocks
            let first = blocks[index], second = blocks[index + 1]
            if name == "calculus" { #expect(second.relatedBlockIDs == [first.id]) }
            let joined = try #require(first.mergingForReview(second))
            var history = ReviewHistory()
            history.record(blocks, range: index..<(index + 2), replacingWith: 1, selected: first.id, page: number)
            blocks.replaceSubrange(index..<(index + 2), with: [joined])
            #expect(blocks.count == original.count - 1)
            #expect(blocks.map(\.text).joined(separator: "\n\n") == original.map(\.text).joined(separator: "\n\n"))
            #expect(joined.anchors == first.anchors + second.anchors)
            #expect(!joined.relatedBlockIDs.contains(first.id))
            _ = history.undo(&blocks, selected: first.id, page: number)
            #expect(blocks == original)
            var protected = second
            protected.answer = "Мой ответ"
            #expect(first.mergingForReview(protected) == nil)
        }
    }
}
#endif

#if SWIFT_PACKAGE
import JavaScriptCore

extension StudyIntegrationTests {
    @Test func textbookPageRendersOffline() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../..").standardizedFileURL
        let assets = root.appendingPathComponent("Packages/DesignSystem/Sources/DesignSystem/Resources/Math")
        let context = try #require(JSContext())
        for file in ["katex.min.js", "markdown-it.min.js", "preview.js"] {
            _ = context.evaluateScript(try String(contentsOf: assets.appendingPathComponent(file), encoding: .utf8))
            try #require(context.exception == nil)
        }
        let render = try #require(context.objectForKeyedSubscript("renderMaterialHTML"))
        func html(_ text: String) throws -> String {
            try #require(render.call(withArguments: [text])?.toString())
        }
        let sample = try html(#"$x$ и \(y\) и $$z$$ и \[w\]"#)
        #expect(sample.components(separatedBy: "application/x-tex").count == 5)
        #expect(sample.components(separatedBy: "class=\"study-inline-math\"").count == 3)
        let url = root.appendingPathComponent("Fixtures/book.pdf")
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let page = try MaterialImporter.readPage(data: Data(contentsOf: url), kind: .pdf, page: 104)
        let result = try html(page.blocks.map(\.text).joined(separator: "\n\n"))
        for formula in [#"5\cos t"#, #"\arcsin(r - 1)"#, #"\sin t"#] {
            let rendered = result.contains(">" + formula + "</annotation>")
            #expect(rendered, "Missing formula \(formula)")
        }
        #expect(!result.contains("math-error"))
    }
}
#endif

#if SWIFT_PACKAGE
extension StudyIntegrationTests {
    @Test func originalTopicsSurviveReopening() throws {
        let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Fixtures").standardizedFileURL
        let paths = ["book.pdf", "tickets.pdf"].map { fixtures.appendingPathComponent($0) }
        guard paths.allSatisfy({ FileManager.default.fileExists(atPath: $0.path) }) else { return }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("Practice.sqlite")
        let subjectID: UUID
        var assigned = [PhotoSection]()
        do {
            let store = try StudyStore(storeURL: url)
            subjectID = try #require(store.subjects().first?.id)
            let originals = try paths.map { path in
                let file = try MaterialImporter.original(data: Data(contentsOf: path), filename: path.lastPathComponent)
                let marker = MaterialBlock(text: "Источник · " + file.filename, kind: .text,
                                           anchors: [.init(page: 1, region: nil)], subjectID: subjectID)
                return try store.saveMaterial(StudyCore.Material(filename: file.filename, kind: .pdf,
                    pageCount: file.pages.count, original: file.original, blocks: [marker]))
            }
            let chapters = try MaterialImporter.paragraphs(data: originals[0].original)
            let chapter = try #require(chapters.first { $0.title.hasPrefix("§ 23.") })
            #expect(chapter.reference == 437...441)
            #expect(chapter.examples == 441...445)
            let crop = MaterialRegion(x: 0.04, y: 0.067, width: 0.93, height: 0.164)
            let fragment = PhotoPage(materialID: originals[0].id, page: 446, region: crop)
            let scan = PhotoPage(materialID: originals[1].id, page: 2)
            for purpose in PhotoSection.Purpose.allCases {
                let pages: [PhotoPage]
                switch purpose {
                case .practice: pages = chapter.tasks.map { PhotoPage(materialID: originals[0].id, page: $0) }
                case .training: pages = try #require(chapter.examples).map { PhotoPage(materialID: originals[0].id, page: $0) }
                case .theory: pages = try #require(chapter.reference).map { PhotoPage(materialID: originals[0].id, page: $0) }
                case .proof: pages = [fragment]
                case .exam, .ticket: pages = [scan, fragment]
                }
                let item = PhotoSection(title: chapter.title, purpose: purpose, pages: pages)
                try store.appendPhotos(item, subjectID: subjectID)
                assigned.append(item)
            }
        }
        let reopened = try StudyStore(storeURL: url)
        let saved = try reopened.photoSections(subjectID)
        #expect(saved == assigned)
        #expect(saved.filter { $0.purpose.isExamEntry }.count == 2)
        #expect(try reopened.materialSummaries(subjectID: subjectID).count == 2)
        for item in saved {
            let page = try #require(item.pages.first)
            let source = try #require(try reopened.material(id: page.materialID))
            let image = try MaterialImporter.preview(data: source.original, kind: .pdf, page: page.page)
            #expect(image.width > 500)
        }
    }
}
#endif
