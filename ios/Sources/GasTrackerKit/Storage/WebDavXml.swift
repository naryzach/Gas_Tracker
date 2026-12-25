import Foundation

/// Parses WebDAV `PROPFIND` XML responses (ported from Android `WebDavXml.kt`).
public enum WebDavXml {
    public struct Entry: Equatable, Sendable {
        public let href: String
        public let isFolder: Bool
        public let size: Int64?
        public let modifiedMillis: Int64?

        public init(href: String, isFolder: Bool, size: Int64?, modifiedMillis: Int64?) {
            self.href = href
            self.isFolder = isFolder
            self.size = size
            self.modifiedMillis = modifiedMillis
        }

        public var name: String {
            let trimmed = href.hasSuffix("/") ? String(href.dropLast()) : href
            let last = trimmed.split(separator: "/").last.map(String.init) ?? trimmed
            return last.removingPercentEncoding ?? last
        }
    }

    public static func parse(_ xml: String) throws -> [Entry] {
        guard let data = xml.data(using: .utf8) else { return [] }
        let delegate = DavXmlParserDelegate()
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = true
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        guard parser.parse() else {
            throw BackupError.message("The server's folder listing couldn't be read.")
        }
        return delegate.entries
    }

    private final class DavXmlParserDelegate: NSObject, XMLParserDelegate {
        var entries: [Entry] = []

        private var inResponse = false
        private var currentTag: String? = nil
        private var buffer = ""

        private var href: String? = nil
        private var isFolder = false
        private var size: Int64? = nil
        private var modifiedMillis: Int64? = nil

        private static let rfc1123: DateFormatter = {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = TimeZone(secondsFromGMT: 0)
            f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
            return f
        }()

        func parser(
            _ parser: XMLParser,
            didStartElement elementName: String,
            namespaceURI: String?,
            qualifiedName qName: String?,
            attributes attributeDict: [String: String] = [:]
        ) {
            let local = elementName.lowercased()
            if local == "response" {
                inResponse = true
                href = nil
                isFolder = false
                size = nil
                modifiedMillis = nil
            } else if inResponse {
                if local == "collection" {
                    isFolder = true
                } else if local == "href" || local == "getcontentlength" || local == "getlastmodified" {
                    currentTag = local
                    buffer = ""
                }
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            if currentTag != nil {
                buffer.append(string)
            }
        }

        func parser(
            _ parser: XMLParser,
            didEndElement elementName: String,
            namespaceURI: String?,
            qualifiedName qName: String?
        ) {
            let local = elementName.lowercased()
            if inResponse {
                if local == currentTag {
                    let trimmed = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        switch local {
                        case "href":
                            if href == nil { href = trimmed }
                        case "getcontentlength":
                            if size == nil { size = Int64(trimmed) }
                        case "getlastmodified":
                            if modifiedMillis == nil, let date = Self.rfc1123.date(from: trimmed) {
                                modifiedMillis = Int64(date.timeIntervalSince1970 * 1000)
                            }
                        default:
                            break
                        }
                    }
                    currentTag = nil
                    buffer = ""
                } else if local == "response" {
                    if let h = href {
                        entries.append(Entry(href: h, isFolder: isFolder, size: size, modifiedMillis: modifiedMillis))
                    }
                    inResponse = false
                }
            }
        }
    }
}
