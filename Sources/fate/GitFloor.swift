import FateCore
import Foundation

/// `fate guard --git staged|tracked`: git-gulvet. Kjører bare regler med scope `.everyone`, så
/// mennesket kan committe `approved: true`. Git kalles her i CLI-målet; FateCore starter ingen prosesser.
enum GitFloorCommand {
    static func run(mode: GitMode, repo: String?) -> Int32 {
        let start = repo ?? FileManager.default.currentDirectoryPath
        guard let top = git(["-C", start, "rev-parse", "--show-toplevel"]).flatMap({ String(decoding: $0, as: UTF8.self).trimmingCharacters(in: .newlines) }),
              let root = try? PathResolution.physical(top) else {
            printError("fate guard --git: fant ikke git-repo fra \(start)")
            return 2
        }
        let listArgs = mode == .staged
            ? ["diff", "--cached", "--name-only", "--diff-filter=ACMR", "-z"]
            : ["ls-files", "-z"]
        guard let list = git(["-C", root] + listArgs) else {
            printError("fate guard --git: kunne ikke liste filer")
            return 2
        }
        let paths = list.split(separator: 0).map { String(decoding: $0, as: UTF8.self) }
        let rules = GuardEngine.rules(for: .everyone)
        var denied = 0
        for rel in paths {
            let data = mode == .staged
                ? git(["-C", root, "show", ":\(rel)"])
                : FileManager.default.contents(atPath: root + "/" + rel)
            // Binærfiler og filer som ikke kan leses (for eksempel slettede undermoduler) hoppes over.
            guard let data, !data.contains(0), let text = String(data: data, encoding: .utf8) else { continue }
            let request = GuardRequest(harness: .git, tool: "git \(mode.rawValue)", target: .inside(root: root, rel: rel),
                                       operation: .write(content: text, append: false))
            if case .deny(let rule, let reason) = GuardEngine.evaluate(request, rules: rules) {
                printError("BLOKKERT (fate guard/\(rule?.rawValue ?? "sti")): \(reason)")
                denied += 1
            }
        }
        if denied > 0 {
            printError("fate guard --git \(mode.rawValue): \(denied) fil(er) brøt regler som gjelder alle")
            return 1
        }
        return 0
    }

    /// Kjører git og gir stdout, eller `nil` ved feil.
    private static func git(_ args: [String]) -> Data? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        p.arguments = ["git"] + args
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return nil }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return p.terminationStatus == 0 ? data : nil
    }
}
