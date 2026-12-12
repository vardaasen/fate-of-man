import CryptoKit
import Foundation

/// Avtrykket `sha256:<64 små heksadesimale tegn>`.
public struct TextHash: Sendable, Hashable, Codable, CustomStringConvertible {
    public let rawValue: String

    public init(rawValue: String) { self.rawValue = rawValue }

    public var description: String { rawValue }

    /// Avtrykket av normaliserte bytes (steg 8).
    public init(normalized: [UInt8]) {
        rawValue = "sha256:" + SHA256.hash(data: Data(normalized)).map { String(format: "%02x", $0) }.joined()
    }
}

/// Uttrekket og avtrykket av `fate_text` (`## text_hash` i `docs/schema/content.md`). Alt gjøres
/// på bytes, fordi `"\r\n"` er ett `Character` i Swift.
public enum FateText {
    public enum Extraction: Sendable, Hashable {
        /// Seksjonen etter normalisering (steg 7) og avtrykket (steg 8).
        case text(normalized: [UInt8], hash: TextHash)
        /// Overskriften står ikke nøyaktig én gang utenfor kodeblokker (CF3).
        case headingNotOnce(count: Int)
        /// Filen er ikke gyldig UTF-8 (CF3).
        case invalidUTF8
    }

    static let lf: UInt8 = 0x0A, cr: UInt8 = 0x0D, space: UInt8 = 0x20, tab: UInt8 = 0x09
    static let hash: UInt8 = 0x23, backtick: UInt8 = 0x60, tilde: UInt8 = 0x7E

    /// Steg 1–8 for en hel fil.
    public static func extract(_ data: [UInt8], heading: String) -> Extraction {
        guard String(bytes: data, encoding: .utf8) != nil else { return .invalidUTF8 }
        let lines = self.lines(data.starts(with: [0xEF, 0xBB, 0xBF]) ? Array(data.dropFirst(3)) : data)
        var start = 0
        if lines.first == Array("---".utf8) {
            start = (lines.indices.dropFirst().first { lines[$0] == Array("---".utf8) } ?? lines.count - 1) + 1
        }
        let headingBytes = Array(heading.utf8)
        let level = headingBytes.prefix { $0 == hash }.count
        let hits = classify(lines, from: start).filter { $0.outside && trimTrailing(lines[$0.index]) == headingBytes }
        guard hits.count == 1 else { return .headingNotOnce(count: hits.count) }
        var section: [[UInt8]] = []
        for line in classify(lines, from: hits[0].index + 1) {
            if line.outside, let l = atxLevel(lines[line.index]), l <= level { break }
            section.append(lines[line.index])
        }
        let normalized = normalize(section)
        return .text(normalized: normalized, hash: TextHash(normalized: normalized))
    }

    /// Steg 2, 3, 7 og 8 for en seksjon som allerede er skilt ut (testvektorene).
    public static func hash(section: [UInt8]) -> TextHash {
        TextHash(normalized: normalize(lines(section)))
    }

    /// Ord i normalisert `fate_text`: de største sekvensene uten Unicode-blanktegn (`White_Space`).
    public static func words(_ normalized: [UInt8]) -> Int {
        var count = 0, inWord = false
        for scalar in String(decoding: normalized, as: UTF8.self).unicodeScalars {
            if scalar.properties.isWhitespace {
                inWord = false
            } else if !inWord {
                inWord = true
                count += 1
            }
        }
        return count
    }

    // MARK: Stegene

    /// Steg 2 og 3: CRLF og CR blir LF, og teksten deles på LF.
    static func lines(_ data: [UInt8]) -> [[UInt8]] {
        var out: [[UInt8]] = [], current: [UInt8] = []
        var i = 0
        while i < data.count {
            let b = data[i]
            if b == cr || b == lf {
                out.append(current)
                current = []
                if b == cr, i + 1 < data.count, data[i + 1] == lf { i += 1 }
            } else {
                current.append(b)
            }
            i += 1
        }
        out.append(current)
        return out
    }

    /// Steg 7.
    static func normalize(_ section: [[UInt8]]) -> [UInt8] {
        var lines = section.map(trimTrailing)
        while lines.first?.isEmpty == true { lines.removeFirst() }
        while lines.last?.isEmpty == true { lines.removeLast() }
        return Array(lines.joined(separator: [lf]))
    }

    static func trimTrailing(_ line: [UInt8]) -> [UInt8] {
        var end = line.count
        while end > 0, line[end - 1] == space || line[end - 1] == tab { end -= 1 }
        return Array(line[..<end])
    }

    /// Innrykk: 0–3 mellomrom. Gir resten av linjen, eller `nil` ved fire mellomrom eller mer.
    static func afterIndent(_ line: [UInt8]) -> ArraySlice<UInt8>? {
        let indent = line.prefix { $0 == space }.count
        return indent <= 3 ? line[indent...] : nil
    }

    /// Åpningen av en kodeblokk: tegnet og antallet.
    static func fenceOpen(_ line: [UInt8]) -> (UInt8, Int)? {
        guard let rest = afterIndent(line), let c = rest.first, c == backtick || c == tilde else { return nil }
        let run = rest.prefix { $0 == c }.count
        return run >= 3 ? (c, run) : nil
    }

    static func fenceCloses(_ line: [UInt8], _ open: (UInt8, Int)) -> Bool {
        guard let rest = afterIndent(line) else { return false }
        let run = rest.prefix { $0 == open.0 }.count
        return run >= open.1 && rest.dropFirst(run).allSatisfy { $0 == space || $0 == tab }
    }

    /// Nivået til en ATX-overskrift: 0–3 mellomrom, 1–6 `#` og så mellomrom, tabulator eller linjeslutt.
    static func atxLevel(_ line: [UInt8]) -> Int? {
        guard let rest = afterIndent(line) else { return nil }
        let n = rest.prefix { $0 == hash }.count
        guard (1...6).contains(n) else { return nil }
        let next = rest.dropFirst(n).first
        return next == nil || next == space || next == tab ? n : nil
    }

    /// Linjene fra `start`, med om hver står utenfor en kodeblokk. Linjene som åpner og lukker
    /// en blokk, regnes som inne i den.
    static func classify(_ lines: [[UInt8]], from start: Int) -> [(index: Int, outside: Bool)] {
        var out: [(Int, Bool)] = []
        var open: (UInt8, Int)?
        for i in lines.indices where i >= start {
            if let current = open {
                if fenceCloses(lines[i], current) { open = nil }
                out.append((i, false))
            } else if let opened = fenceOpen(lines[i]) {
                open = opened
                out.append((i, false))
            } else {
                out.append((i, true))
            }
        }
        return out
    }
}
