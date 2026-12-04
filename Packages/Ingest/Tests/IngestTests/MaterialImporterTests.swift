import CoreGraphics
import CoreText
import Foundation
import ImageIO
import PDFKit
import Testing
@testable import Ingest

struct MaterialImporterTests {
    @Test
    func textPDFUsesPageCoordinatesAfterRotation() throws {
        let pdf = try #require(PDFDocument(data: makePDF()))
        let page = try #require(pdf.page(at: 0))
        page.rotation = 90
        let data = try #require(pdf.dataRepresentation())

        let result = try MaterialImporter.read(data: data, filename: "fixture.pdf")
        let block = try #require(result.pages.first?.blocks.first)
        let region = try #require(block.region)
        #expect(result.kind == .pdf)
        #expect(result.pages.map(\.number) == [1])
        #expect(block.text == "Problem 1. Find x.")
        #expect(block.kind == .problem)
        #expect(block.confidence == nil)
        #expect(region.minX > 0.75)
        #expect(region.minY > 0.04 && region.minY < 0.16)

        let preview = try MaterialImporter.preview(data: result.original, kind: .pdf, page: 1)
        #expect(preview.width == 750)
        #expect(preview.height == 600)
    }

    @Test
    func previewAppliesImageOrientation() throws {
        let data = try makePhoto()
        let preview = try MaterialImporter.preview(data: data, kind: .image, page: 1)
        #expect(preview.width == 40)
        #expect(preview.height == 20)
    }

    @Test
    func keepsSourceAndOtherPagesIfOnePageCannotBeRecognized() throws {
        let data = try makePDF(includeRasterPage: true)
        let result = try MaterialImporter.read(data: data, filename: "scan.pdf") { _ in
            throw NSError(domain: "SyntheticOCRFailure", code: 5)
        }

        #expect(result.original == data)
        #expect(result.pages.map(\.number) == [1, 2])
        #expect(result.pages[0].blocks.count == 1)
        #expect(result.pages[0].ocrFailure == nil)
        #expect(result.pages[1].blocks.isEmpty)
        #expect(result.pages[1].ocrFailure?.contains("SyntheticOCRFailure: 5") == true)
        let preview = try MaterialImporter.preview(data: result.original, kind: result.kind, page: 2)
        #expect(preview.width > 0 && preview.height > 0)
    }

    @Test
    func keepsTextFromPagesAfterTitlePage() throws {
        let data = try makePDF(includeRasterPage: true)
        let result = try MaterialImporter.read(data: data, filename: "lecture.pdf") { _ in
            [RecognizedLine(text: "Lecture body on page two.")]
        }

        #expect(result.pages.map(\.number) == [1, 2])
        #expect(result.pages[0].blocks.first?.text == "Problem 1. Find x.")
        #expect(result.pages[1].blocks.first?.text == "Lecture body on page two.")
        #expect(result.pages[1].ocrFailure == nil)
    }

    @Test
    func blankPhotoRemainsEditableWithoutAFailure() throws {
        let data = try makePhoto()
        let result = try MaterialImporter.read(data: data, filename: "blank.jpg") { image in
            #expect(image.width == 40 && image.height == 20)
            return []
        }

        let page = try #require(result.pages.first)
        #expect(result.original == data)
        #expect(result.kind == .image)
        #expect(page.blocks.isEmpty)
        #expect(page.ocrFailure == nil)
    }

    @Test
    func sparsePhotoUsesOverlappingTilesWithoutDuplicatingTheHeading() throws {
        let photo = try makeRasterImage(width: 1000, height: 1000)
        let data = NSMutableData()
        let encoder = try #require(CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(encoder, photo, nil)
        #expect(CGImageDestinationFinalize(encoder))
        var pass = 0
        let result = try MaterialImporter.read(data: data as Data, filename: "notes.png") { _ in
            defer { pass += 1 }
            switch pass {
            case 0:
                return [RecognizedLine(text: "Heading", region: CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.05))]
            case 1:
                return [RecognizedLine(text: "Heading", region: CGRect(x: 0.16, y: 0.16, width: 0.32, height: 0.08))]
            case 4:
                return [RecognizedLine(text: "Small print", region: CGRect(x: 0.45, y: 0.45, width: 0.3, height: 0.08))]
            default: return []
            }
        }
        let text = result.pages[0].blocks.map(\.text).joined(separator: "\n")
        #expect(pass == 5)
        #expect(text.components(separatedBy: "Heading").count == 2)
        #expect(text.contains("Small print"))
        #expect(result.pages[0].blocks.last?.region?.maxY ?? 0 > 0.70)
    }

    @Test
    func photoWithTwoColumnsReadsEachColumnBeforeTheNext() {
        let lines = (0..<3).flatMap { row -> [RecognizedLine] in
            let y = Double(row) * 0.17 + 0.18
            return [
                RecognizedLine(text: "left \(row)", region: CGRect(x: 0.07, y: y, width: 0.32, height: 0.05)),
                RecognizedLine(text: "right \(row)", region: CGRect(x: 0.57, y: y, width: 0.33, height: 0.05))
            ]
        }
        #expect(MaterialImporter.orderPhotoLines(lines).map(\.text) ==
                ["left 0", "left 1", "left 2", "right 0", "right 1", "right 2"])
    }

    @Test
    func legacyPdfGlyphsRequireReview() {
        #expect(ImportedBlock(text: "A \u{F0C8} B", kind: .problem).needsReview)
        #expect(!ImportedBlock(text: "A ∪ B", kind: .problem).needsReview)
    }

    private func makePhoto() throws -> Data {
        let original = try makeRasterImage()
        let data = NSMutableData()
        let encoder = try #require(CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(encoder, original, [kCGImagePropertyOrientation: 6] as CFDictionary)
        #expect(CGImageDestinationFinalize(encoder))
        return data as Data
    }

    private func makeRasterImage(width: Int = 20, height: Int = 40) throws -> CGImage {
        let canvas = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        return try #require(canvas.makeImage())
    }

    private func makePDF(includeRasterPage: Bool = false) throws -> Data {
        let data = NSMutableData()
        let consumer = try #require(CGDataConsumer(data: data))
        var bounds = CGRect(x: 0, y: 0, width: 200, height: 250)
        let context = try #require(CGContext(consumer: consumer, mediaBox: &bounds, nil))
        let font = CTFontCreateWithName("Helvetica" as CFString, 14, nil)
        func drawText(_ text: String, at point: CGPoint) {
            let attributed = NSAttributedString(string: text, attributes: [.init(kCTFontAttributeName as String): font])
            context.textPosition = point
            CTLineDraw(CTLineCreateWithAttributedString(attributed), context)
        }

        context.beginPDFPage(nil)
        drawText("Problem 1. Find x.", at: CGPoint(x: 20, y: 220))
        context.endPDFPage()
        if includeRasterPage {
            context.beginPDFPage(nil)
            context.draw(try makeRasterImage(), in: bounds)
            drawText("Page 2 of 2", at: CGPoint(x: 20, y: 20))
            context.endPDFPage()
        }
        context.closePDF()
        return data as Data
    }
}
