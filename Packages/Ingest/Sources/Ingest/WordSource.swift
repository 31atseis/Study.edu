import Compression
import CoreGraphics
import CoreText
import Foundation
import ImageIO

enum WordSource {
    static func pdf(from data: Data) throws -> Data {
        let archive = try Archive(data)
        let relationships = Reader(relationships: true)
        let relationshipPath = "word/_rels/document.xml.rels"
        if archive.entries[relationshipPath] != nil {
            try relationships.parse(archive.read(relationshipPath))
        }
        let document = Reader(relationships: false)
        try document.parse(archive.read("word/document.xml"))
        let output = NSMutableData()
        var page = CGRect(x: 0, y: 0, width: 595, height: 842)
        guard let consumer = CGDataConsumer(data: output),
              let context = CGContext(consumer: consumer, mediaBox: &page, nil) else {
            throw MaterialImportError.unreadableWord
        }
        let content = page.insetBy(dx: 42, dy: 42)
        var pages = 0
        var decodedBytes = 0
        for piece in document.pieces {
            switch piece {
            case let .text(text):
                let font = CTFontCreateWithName("Helvetica" as CFString, 15, nil)
                let attributed = NSAttributedString(string: text, attributes: [.init(kCTFontAttributeName as String): font])
                let setter = CTFramesetterCreateWithAttributedString(attributed)
                let path = CGPath(rect: content, transform: nil)
                var offset = 0
                while offset < attributed.length {
                    let frame = CTFramesetterCreateFrame(setter, CFRange(location: offset, length: 0), path, nil)
                    let length = CTFrameGetVisibleStringRange(frame).length
                    guard length > 0 else { throw MaterialImportError.unreadableWord }
                    context.beginPDFPage(nil)
                    CTFrameDraw(frame, context)
                    context.endPDFPage()
                    pages += 1
                    offset += length
                }
            case let .image(id):
                guard let target = relationships.targets[id], target.hasPrefix("media/") else {
                    throw MaterialImportError.unreadableWord
                }
                let bytes = try archive.read("word/" + target)
                decodedBytes += bytes.count
                guard decodedBytes <= 100_000_000,
                      let source = CGImageSourceCreateWithData(bytes as CFData, nil),
                      let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                          kCGImageSourceCreateThumbnailFromImageAlways: true,
                          kCGImageSourceCreateThumbnailWithTransform: true,
                          kCGImageSourceThumbnailMaxPixelSize: 2800
                      ] as CFDictionary) else { throw MaterialImportError.unreadableWord }
                let factor = min(content.width / CGFloat(image.width), content.height / CGFloat(image.height))
                let size = CGSize(width: CGFloat(image.width) * factor, height: CGFloat(image.height) * factor)
                context.beginPDFPage(nil)
                context.draw(image, in: CGRect(x: content.midX - size.width / 2,
                                               y: content.maxY - size.height, width: size.width, height: size.height))
                context.endPDFPage()
                pages += 1
            }
        }
        context.closePDF()
        guard pages > 0 else { throw MaterialImportError.unreadableWord }
        return output as Data
    }

    private enum Piece {
        case text(String), image(String)
    }

    private final class Reader: NSObject, XMLParserDelegate {
        let relationships: Bool
        var pieces: [Piece] = []
        var targets: [String: String] = [:]
        private var buffer = ""
        private var readingText = false

        init(relationships: Bool) { self.relationships = relationships }

        func parse(_ data: Data) throws {
            let parser = XMLParser(data: data)
            parser.delegate = self
            guard parser.parse() else { throw MaterialImportError.unreadableWord }
            flush()
        }

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                    qualifiedName: String?, attributes: [String: String]) {
            if relationships {
                if name == "Relationship", attributes["TargetMode"] != "External",
                   let id = attributes["Id"], let target = attributes["Target"] {
                    targets[id] = target
                }
            } else if name == "w:t" {
                readingText = true
            } else if name == "w:tab" {
                buffer.append("\t")
            } else if name == "w:br" {
                buffer.append("\n")
            } else if name == "a:blip" || name == "v:imagedata" {
                if let id = attributes["r:embed"] ?? attributes["r:id"] {
                    flush()
                    pieces.append(.image(id))
                }
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            if readingText { buffer.append(string) }
        }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            if name == "w:t" { readingText = false }
            if name == "w:p" { buffer.append("\n") }
        }

        private func flush() {
            let content = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
            if !content.isEmpty { pieces.append(.text(content)) }
            buffer = ""
        }
    }

    private struct Archive {
        struct Entry {
            let offset: Int
            let compressed: Int
            let size: Int
            let method: UInt32
        }

        let bytes: Data
        let entries: [String: Entry]

        init(_ bytes: Data) throws {
            guard bytes.count >= 22, bytes.count <= 100_000_000 else { throw MaterialImportError.unreadableWord }
            self.bytes = bytes
            let last = bytes.count - 22
            let first = max(0, last - 65_535)
            guard let end = stride(from: last, through: first, by: -1).first(where: {
                Self.integer(bytes, $0, 4) == 0x06054B50 &&
                    $0 + 22 + Int(Self.integer(bytes, $0 + 20, 2)) == bytes.count
            }), Self.integer(bytes, end + 4, 4) == 0 else { throw MaterialImportError.unreadableWord }

            var index = Int(Self.integer(bytes, end + 16, 4))
            let count = Int(Self.integer(bytes, end + 10, 2))
            guard count <= 4000 else { throw MaterialImportError.unreadableWord }
            var entries: [String: Entry] = [:]
            for _ in 0..<count {
                guard index + 46 <= end, Self.integer(bytes, index, 4) == 0x02014B50 else {
                    throw MaterialImportError.unreadableWord
                }
                let nameLength = Int(Self.integer(bytes, index + 28, 2))
                let next = index + 46 + nameLength + Int(Self.integer(bytes, index + 30, 2))
                    + Int(Self.integer(bytes, index + 32, 2))
                guard next <= end else { throw MaterialImportError.unreadableWord }
                let name = String(decoding: bytes[(index + 46)..<(index + 46 + nameLength)], as: UTF8.self)
                if Self.integer(bytes, index + 8, 2) & 1 == 0 {
                    entries[name] = Entry(offset: Int(Self.integer(bytes, index + 42, 4)),
                                          compressed: Int(Self.integer(bytes, index + 20, 4)),
                                          size: Int(Self.integer(bytes, index + 24, 4)),
                                          method: Self.integer(bytes, index + 10, 2))
                }
                index = next
            }
            self.entries = entries
        }

        func read(_ name: String) throws -> Data {
            guard let item = entries[name], item.size > 0, item.size <= 24_000_000,
                  item.offset + 30 <= bytes.count,
                  Self.integer(bytes, item.offset, 4) == 0x04034B50 else { throw MaterialImportError.unreadableWord }
            let start = item.offset + 30 + Int(Self.integer(bytes, item.offset + 26, 2))
                + Int(Self.integer(bytes, item.offset + 28, 2))
            guard start + item.compressed <= bytes.count, item.compressed > 0 else {
                throw MaterialImportError.unreadableWord
            }
            let input = bytes.subdata(in: start..<(start + item.compressed))
            if item.method == 0, input.count == item.size { return input }
            guard item.method == 8 else { throw MaterialImportError.unreadableWord }
            var result = Data(count: item.size)
            let size = result.withUnsafeMutableBytes { destination in
                input.withUnsafeBytes { source in
                    compression_decode_buffer(destination.bindMemory(to: UInt8.self).baseAddress!, item.size,
                                              source.bindMemory(to: UInt8.self).baseAddress!, input.count, nil,
                                              COMPRESSION_ZLIB)
                }
            }
            guard size == item.size else { throw MaterialImportError.unreadableWord }
            return result
        }

        private static func integer(_ data: Data, _ offset: Int, _ length: Int) -> UInt32 {
            (0..<length).reduce(0) { $0 | UInt32(data[offset + $1]) << ($1 * 8) }
        }
    }
}
