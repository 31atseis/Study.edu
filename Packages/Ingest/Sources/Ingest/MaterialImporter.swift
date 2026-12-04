import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import Vision

public enum MaterialImportError: LocalizedError {
    case unreadableImage
    case unreadablePDF
    case lockedPDF
    case missingPage(Int)
    case couldNotRenderPage(Int)

    public var errorDescription: String? {
        switch self {
        case .unreadableImage: return "Не удалось открыть изображение."
        case .unreadablePDF: return "Не удалось открыть PDF."
        case .lockedPDF: return "PDF защищён паролем. Открой незашифрованную копию."
        case let .missingPage(page): return "В исходнике нет страницы \(page)."
        case let .couldNotRenderPage(page): return "Не удалось отобразить страницу \(page)."
        }
    }
}

public enum MaterialImporter {
    private static let maxImageSide = 2800
    private static let unitRect = CGRect(x: 0, y: 0, width: 1, height: 1)

    public static func read(from url: URL) throws -> ImportedDocument {
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
        return try read(data: Data(contentsOf: url), filename: url.lastPathComponent)
    }

    public static func read(data: Data, filename: String) throws -> ImportedDocument {
        try read(data: data, filename: filename, recognizeText: recognize)
    }

    static func read(
        data: Data, filename: String, recognizeText: (CGImage) throws -> [RecognizedLine]
    ) throws -> ImportedDocument {
        let kind: ImportKind
        let pages: [ImportedPage]
        if data.prefix(1024).range(of: Data("%PDF-".utf8)) != nil
            || (filename as NSString).pathExtension.lowercased() == "pdf" {
            kind = .pdf
            let document = try openPDF(data)
            pages = try (1...document.pageCount).map { number in
                try autoreleasepool {
                    guard let page = document.page(at: number - 1) else {
                        throw MaterialImportError.missingPage(number)
                    }
                    if let extracted = pdfLines(page), !extracted.isEmpty {
                        return ImportedPage(number: number, blocks: Markup.blocks(from: extracted))
                    }
                    let image = try renderPDFPage(page, number: number)
                    return ocrPage(image, number: number, recognizeText: recognizeText)
                }
            }
        } else {
            kind = .image
            let image = try makeImage(data)
            pages = [ocrPage(image, number: 1, recognizeText: recognizeText)]
        }
        return ImportedDocument(original: data, filename: filename, kind: kind, pages: pages)
    }

    public static func preview(data: Data, kind: ImportKind, page: Int) throws -> CGImage {
        guard page > 0 else { throw MaterialImportError.missingPage(page) }
        switch kind {
        case .image:
            guard page == 1 else { throw MaterialImportError.missingPage(page) }
            return try makeImage(data)
        case .pdf:
            let document = try openPDF(data)
            guard page <= document.pageCount, let pdfPage = document.page(at: page - 1) else {
                throw MaterialImportError.missingPage(page)
            }
            return try renderPDFPage(pdfPage, number: page)
        }
    }

    private static func openPDF(_ data: Data) throws -> PDFDocument {
        guard let document = PDFDocument(data: data) else { throw MaterialImportError.unreadablePDF }
        guard !document.isLocked else { throw MaterialImportError.lockedPDF }
        guard document.pageCount > 0 else { throw MaterialImportError.unreadablePDF }
        return document
    }

    private static func makeImage(_ data: Data) throws -> CGImage {
        let creationOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        let thumbnailOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxImageSide,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, creationOptions as CFDictionary),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions as CFDictionary) else {
            throw MaterialImportError.unreadableImage
        }
        return image
    }

    private static func pdfLines(_ page: PDFPage) -> [RecognizedLine]? {
        guard let pdfPage = page.pageRef,
              let visualSize = visualSize(of: pdfPage),
              let string = page.string?.trimmingCharacters(in: .whitespacesAndNewlines),
              hasSearchableContent(string) else { return nil }

        let target = CGRect(origin: .zero, size: visualSize)
        let transform = pdfPage.getDrawingTransform(.cropBox, rect: target, rotate: 0, preserveAspectRatio: true)
        let selection = page.selection(for: NSRange(location: 0, length: page.numberOfCharacters))
        let lines = selection?.selectionsByLine().compactMap { line -> RecognizedLine? in
            guard let text = line.string, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return nil
            }

            let rect = line.bounds(for: page).applying(transform)
            let normalized = CGRect(
                x: rect.minX / visualSize.width,
                y: (visualSize.height - rect.maxY) / visualSize.height,
                width: rect.width / visualSize.width,
                height: rect.height / visualSize.height
            )
            return RecognizedLine(text: text, region: clipped(normalized))
        } ?? []
        return lines.isEmpty
            ? string.components(separatedBy: .newlines).map { RecognizedLine(text: $0) }
            : lines
    }

    private static func hasSearchableContent(_ text: String) -> Bool {
        // Scanned pages can have a searchable footer while the body is still an image.
        let pageNumber = #"^(?:(?:page|страница|стр\.?|лист)\s*)?\d+(?:\s*(?:/|of|из)\s*\d+)?$"#
        guard text.range(of: pageNumber, options: [.regularExpression, .caseInsensitive]) == nil else {
            return false
        }
        return text.unicodeScalars.contains(where: CharacterSet.letters.contains)
            || text.filter { !$0.isWhitespace }.count > 5
    }

    private static func visualSize(of pdfPage: CGPDFPage) -> CGSize? {
        let box = pdfPage.getBoxRect(.cropBox)
        let rotated = !pdfPage.rotationAngle.isMultiple(of: 180)
        let width = rotated ? box.height : box.width
        let height = rotated ? box.width : box.height
        guard width.isFinite, height.isFinite, width > 0, height > 0 else { return nil }
        return CGSize(width: width, height: height)
    }

    private static func renderPDFPage(_ page: PDFPage, number: Int) throws -> CGImage {
        guard let pdfPage = page.pageRef, let size = visualSize(of: pdfPage) else {
            throw MaterialImportError.couldNotRenderPage(number)
        }

        let scale = min(3, CGFloat(maxImageSide) / max(size.width, size.height))
        let width = max(1, Int(ceil(size.width * scale)))
        let height = max(1, Int(ceil(size.height * scale)))
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else {
            throw MaterialImportError.couldNotRenderPage(number)
        }
        context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        context.fill(bounds)
        context.concatenate(pdfPage.getDrawingTransform(.cropBox, rect: bounds, rotate: 0, preserveAspectRatio: true))
        context.drawPDFPage(pdfPage)
        guard let image = context.makeImage() else { throw MaterialImportError.couldNotRenderPage(number) }
        return image
    }

    private static func ocrPage(
        _ image: CGImage, number: Int, recognizeText: (CGImage) throws -> [RecognizedLine]
    ) -> ImportedPage {
        do {
            let blocks = Markup.blocks(from: try recognizeText(image))
            return ImportedPage(number: number, blocks: blocks)
        } catch {
            let failure = error as NSError
            return ImportedPage(
                number: number, blocks: [],
                ocrFailure: "Не удалось распознать текст на странице \(number) (\(failure.domain): \(failure.code))."
            )
        }
    }

    private static func recognize(_ image: CGImage) throws -> [RecognizedLine] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false

        if #available(macOS 12, iOS 15, *) {
            if let supported = try? request.supportedRecognitionLanguages() {
                let preferred = ["ru", "en"].compactMap { code in
                    supported.first { $0 == code || $0.hasPrefix(code + "-") }
                }
                if !preferred.isEmpty { request.recognitionLanguages = preferred }
            }
        } else {
            request.recognitionLanguages = ["en-US"]
        }

        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        return (request.results ?? []).compactMap { observation in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            let bounds = observation.boundingBox
            return RecognizedLine(
                text: candidate.string,
                confidence: Double(candidate.confidence),
                region: clipped(CGRect(x: bounds.minX, y: 1 - bounds.maxY, width: bounds.width, height: bounds.height))
            )
        }.sorted { left, right in
            let leftRegion = left.region ?? .zero
            let rightRegion = right.region ?? .zero
            if leftRegion.minY == rightRegion.minY { return leftRegion.minX < rightRegion.minX }
            return leftRegion.minY < rightRegion.minY
        }
    }

    private static func clipped(_ rect: CGRect) -> CGRect? {
        let region = unitRect.intersection(rect)
        return region.isNull || region.isEmpty ? nil : region
    }
}
