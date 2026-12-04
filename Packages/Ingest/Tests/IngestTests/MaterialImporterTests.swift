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

    private func makePhoto() throws -> Data {
        let original = try makeRasterImage()
        let data = NSMutableData()
        let encoder = try #require(CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(encoder, original, [kCGImagePropertyOrientation: 6] as CFDictionary)
        #expect(CGImageDestinationFinalize(encoder))
        return data as Data
    }

    private func makeRasterImage() throws -> CGImage {
        let canvas = try #require(CGContext(
            data: nil, width: 20, height: 40, bitsPerComponent: 8, bytesPerRow: 0,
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
