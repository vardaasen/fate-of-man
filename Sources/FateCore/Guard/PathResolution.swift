import Foundation

/// Fysisk normalisering av stier (symlenker løst), også for filer som ikke finnes ennå.
public enum PathResolution {
    /// Fysisk, absolutt sti. Nærmeste eksisterende forelder løses med `realpath`, resten legges til.
    /// `.` eller `..` i den delen som ikke finnes, kan ikke løses sikkert og gir feil.
    public static func physical(_ path: String) throws(GuardFailure) -> String {
        guard path.hasPrefix("/") else { throw GuardFailure("intern feil: forventet absolutt sti: \(path)") }
        // Strengoperasjoner, ikke URL: URL tolker `..` på egen måte.
        let parts = path.split(separator: "/").map(String.init)
        var k = parts.count
        var existing = "/" + parts.joined(separator: "/")
        while k > 0 && !exists(existing) {
            if isDanglingSymlink(existing) {
                throw GuardFailure("stien går gjennom en symlenke uten mål – feiler lukket: \(existing)")
            }
            k -= 1
            existing = "/" + parts[..<k].joined(separator: "/")
        }
        let rest = Array(parts[k...])
        if rest.contains(where: { $0 == "." || $0 == ".." }) {
            throw GuardFailure("stien inneholder . eller .. der den ikke finnes – feiler lukket: \(path)")
        }
        guard let real = realpath(existing, nil) else {
            throw GuardFailure("kan ikke løse stien \(existing) – feiler lukket")
        }
        defer { free(real) }
        let base = String(cString: real)
        let joined = ([base == "/" ? "" : base] + rest).joined(separator: "/")
        return joined.isEmpty ? "/" : joined
    }

    /// Fysisk repo-rot: nærmeste katalog oppover fra `start` som har `.git` (katalog eller fil).
    public static func repoRoot(from start: String) throws(GuardFailure) -> String {
        var dir = try physical(start)
        while true {
            if exists(dir + (dir == "/" ? "" : "/") + ".git") { return dir }
            guard dir != "/", let slash = dir.lastIndex(of: "/") else { break }
            dir = slash == dir.startIndex ? "/" : String(dir[..<slash])
        }
        throw GuardFailure("fant ikke git-repo fra \(start) – feiler lukket")
    }

    /// Plassering av `rawPath` relativt til repoet. Relative stier løses mot `cwd`.
    public static func target(rawPath: String, cwd: String?, root: String) -> GuardTarget {
        let absolute: String
        if rawPath.hasPrefix("/") {
            absolute = rawPath
        } else if let cwd, cwd.hasPrefix("/") {
            absolute = cwd + "/" + rawPath
        } else {
            return .unresolvable("relativ sti uten arbeidskatalog: \(rawPath)")
        }
        let physical: String
        do throws(GuardFailure) {
            physical = try PathResolution.physical(absolute)
        } catch {
            return .unresolvable(error.message)
        }
        if physical == root { return .inside(root: root, rel: "") }
        if physical.hasPrefix(root + "/") { return .inside(root: root, rel: String(physical.dropFirst(root.count + 1))) }
        return .outside(physical)
    }

    private static func exists(_ path: String) -> Bool {
        var s = stat()
        return stat(path, &s) == 0
    }

    private static func isDanglingSymlink(_ path: String) -> Bool {
        var s = stat()
        return lstat(path, &s) == 0 && stat(path, &s) != 0
    }
}
