import Foundation

/// En `RepoReader` over fate-innholdet i et git-tre (`ContentTree`), så kontrollen av et
/// øyeblikksbilde kan kjøres på `head` uten at treet sjekkes ut. Den kjenner bare det treet er lest
/// med: deklarasjonen, leddene i `log_dir` og `dirs`, innholdsfilene (`.md`) og loggene (`.jsonl`).
/// Det er alt `ContentChecker.check` leser. En sti utenfor det gir `.missing` eller en lesefeil, aldri
/// et tomt treff, så kontrollen feiler lukket.
struct ContentTreeReader: RepoReader {
    let tree: ContentTree
    let logDir: String

    /// `ContentChecker` leser gjennom `RootedReader` med roten `.`.
    private func normalize(_ path: String) -> String {
        if path == "." { return "" }
        return path.hasPrefix("./") ? String(path.dropFirst(2)) : path
    }

    private func entry(_ path: String) -> TreeEntry? {
        if let entry = tree.structure[path] { return entry }
        if let entry = tree.files[Data(path.utf8)] { return entry }
        let prefix = "\(logDir)/"
        guard path.hasPrefix(prefix) else { return nil }
        return tree.logs.entries[Data(path.dropFirst(prefix.count).utf8)]
    }

    func kind(of path: String) -> PathKind {
        let p = normalize(path)
        if p.isEmpty { return .directory }
        switch entry(p)?.mode {
        case .tree?: return .directory
        case .regular?, .executable?: return .file
        // En symlenke sjekkes med `isSymbolicLink`. En undermodul har ingen filer i treet.
        case .symlink?, .gitlink?, nil: return .missing
        }
    }

    func isSymbolicLink(_ path: String) -> Bool { entry(normalize(path))?.mode == .symlink }

    func isExecutable(_ path: String) -> Bool { entry(normalize(path))?.mode == .executable }

    func list(_ directory: String) throws(ReadError) -> [String] {
        let p = normalize(directory)
        guard kind(of: p) == .directory else {
            throw ReadError(path: directory, message: "er ikke en katalog i git-treet")
        }
        // Leddene i stiene, innholdsfilene og loggene, med hele stien som rå bytes.
        let prefix = Data((p.isEmpty ? "" : "\(p)/").utf8)
        let logs = tree.logs.entries.keys.map { Data("\(logDir)/".utf8) + $0 }
        return Self.names(under: prefix, in: tree.structure.keys.map { Data($0.utf8) })
            .union(Self.names(under: prefix, in: tree.files.keys))
            .union(Self.names(under: prefix, in: logs))
            .sorted()
    }

    /// Navnet rett under `prefix` i hver sti som starter med det. Prefikset sammenlignes som rå bytes.
    /// Et navn som ikke er gyldig UTF-8, er ikke med, men står i `invalidNames`, så det gir et brudd i
    /// stedet for at kontrollen hopper over filen.
    private static func names(under prefix: Data, in paths: some Sequence<Data>) -> Set<String> {
        var names: Set<String> = []
        for path in paths where path.starts(with: prefix) {
            guard let first = path.dropFirst(prefix.count).split(separator: 0x2F).first,
                  let name = String(data: Data(first), encoding: .utf8) else { continue }
            names.insert(name)
        }
        return names
    }

    /// Innholdsfilene og loggene med et navn som ikke er gyldig UTF-8, med hele stien. `list` gir dem
    /// ikke, fordi et navn må være tekst, så kontrollen av `head` melder dem som CL1.
    var invalidNames: [String] {
        let files = tree.files.keys.filter { String(data: $0, encoding: .utf8) == nil }
        let logs = tree.logs.entries.keys.filter { String(data: $0, encoding: .utf8) == nil }.map { Data("\(logDir)/".utf8) + $0 }
        return (files + logs).map(Self.escaped).sorted()
    }

    /// Stien med hver byte utenfor ASCII som `\xff`, så navnet kan skrives i en melding.
    static func escaped(_ path: Data) -> String {
        path.map { byte in
            (0x20..<0x7F).contains(byte) && byte != 0x5C ? String(UnicodeScalar(byte)) : String(format: "\\x%02x", byte)
        }.joined()
    }

    func data(_ path: String) throws(ReadError) -> [UInt8] {
        guard let entry = entry(normalize(path)), entry.mode.isFile else {
            throw ReadError(path: path, message: "er ikke en vanlig fil i git-treet")
        }
        return [UInt8](entry.bytes)
    }

    func read(_ path: String) throws(ReadError) -> String {
        guard let text = String(bytes: try data(path), encoding: .utf8) else {
            throw ReadError(path: path, message: "er ikke gyldig UTF-8")
        }
        return text
    }
}
