import Darwin
import FateCore
import Foundation

/// Id-en til et objekt i git (blob, tre eller commit): nøyaktig 40 (SHA-1) eller 64 (SHA-256) små
/// heksadesimale tegn, slik `git ls-tree -z` og `git diff --raw --no-abbrev -z` skriver den.
struct GitObjectID: Sendable, Hashable, CustomStringConvertible {
    let rawValue: String

    init?(_ bytes: some Collection<UInt8>) {
        guard bytes.count == 40 || bytes.count == 64,
              bytes.allSatisfy({ ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x61 && $0 <= 0x66) }) else {
            return nil
        }
        rawValue = String(decoding: bytes, as: UTF8.self)
    }

    var description: String { rawValue }
}

/// Én `git cat-file --batch` for én kjøring av `fate gate` eller `fate merge`. Objektene slås opp med
/// objekt-id, ett om gangen: id-en skrives på stdin, og svaret (`<oid> blob <størrelse>`, bytene og LF)
/// leses fra stdout. Et svar som ikke har den formen, `missing`, en annen type enn blob, for få bytes
/// eller en prosess som avslutter for tidlig, gir en feil og aldri tomme bytes.
///
/// `finish()` avslutter prosessen og sjekker at den avsluttet med exit 0. `stop()` avslutter den uansett,
/// også når lesingen feiler underveis, så ingen prosess blir hengende; kall den med `defer`.
final class GitObjectReader {
    private let process = Process()
    private let input: FileHandle
    private let output: FileHandle
    private let errors = DataBox()
    private let errorsRead = DispatchSemaphore(value: 0)
    private var buffer = Data()
    private var running = true

    init(runner: GitRunner) throws(GitError) {
        let inPipe = Pipe(), outPipe = Pipe(), errPipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git", "-C", runner.repo, "cat-file", "--batch"]
        process.environment = runner.environment.apply(to: ProcessInfo.processInfo.environment)
        process.standardInput = inPipe
        process.standardOutput = outPipe
        process.standardError = errPipe
        input = inPipe.fileHandleForWriting
        output = outPipe.fileHandleForReading
        // En skriving etter at git har avsluttet, gir EPIPE i stedet for SIGPIPE, som ville stoppet fate.
        guard fcntl(input.fileDescriptor, F_SETNOSIGPIPE, 1) == 0 else {
            throw .launchFailed("F_SETNOSIGPIPE: \(String(cString: strerror(errno)))")
        }
        do {
            try process.run()
        } catch {
            throw .launchFailed(error.localizedDescription)
        }
        let errors = self.errors, done = errorsRead
        Thread {
            errors.data = errPipe.fileHandleForReading.readDataToEndOfFile()
            done.signal()
        }.start()
    }

    /// Bytene i blobben `oid`.
    func blob(_ oid: GitObjectID) throws(GitError) -> Data {
        guard running else { throw .unreadable(oid, "git cat-file --batch er allerede avsluttet") }
        try write(Data("\(oid.rawValue)\n".utf8), for: oid)
        let header = try BatchHeader(line(for: oid), for: oid)
        let bytes = try take(header.size + 1, for: oid)
        guard bytes.last == 0x0A else { throw .unreadable(oid, "svaret slutter ikke med LF") }
        return Data(bytes.dropLast())
    }

    /// Lukker stdin og venter på prosessen. Gir den mer på stdout, eller avslutter den med noe annet
    /// enn exit 0, er det en feil.
    func finish() throws(GitError) {
        guard running else { return }
        // `running` er sann til prosessen er ventet ut, så `stop()` avslutter den hvis noe her feiler.
        do {
            try input.close()
        } catch {
            throw .commandFailed(args: ["cat-file", "--batch"], exitCode: -1, stderr: "stdin kunne ikke lukkes (\(error.localizedDescription))")
        }
        var rest = buffer
        while true {
            let chunk = try read()
            if chunk.isEmpty { break }
            rest += chunk
        }
        errorsRead.wait()
        process.waitUntilExit()
        running = false
        let stderr = String(decoding: errors.data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard rest.isEmpty, process.terminationStatus == 0 else {
            throw .commandFailed(args: ["cat-file", "--batch"], exitCode: process.terminationStatus,
                                 stderr: rest.isEmpty ? stderr : "uventede bytes etter siste svar")
        }
    }

    /// Avslutter prosessen hvis den fortsatt kjører, uten å sjekke utfallet (etter en feil).
    func stop() {
        guard running else { return }
        running = false
        process.terminate()
        process.waitUntilExit()
    }

    private func write(_ data: Data, for oid: GitObjectID) throws(GitError) {
        do {
            try input.write(contentsOf: data)
        } catch {
            throw .unreadable(oid, "git cat-file --batch tok ikke imot forespørselen (\(error.localizedDescription))")
        }
    }

    /// Neste linje på stdout, uten LF.
    private func line(for oid: GitObjectID) throws(GitError) -> Data {
        while true {
            if let lf = buffer.firstIndex(of: 0x0A) {
                let line = Data(buffer[buffer.startIndex..<lf])
                buffer = Data(buffer[buffer.index(after: lf)...])
                return line
            }
            try fill(for: oid)
        }
    }

    /// Nøyaktig `count` bytes fra stdout.
    private func take(_ count: Int, for oid: GitObjectID) throws(GitError) -> Data {
        while buffer.count < count { try fill(for: oid) }
        let bytes = Data(buffer.prefix(count))
        buffer = Data(buffer.dropFirst(count))
        return bytes
    }

    private func fill(for oid: GitObjectID) throws(GitError) {
        let chunk = try read()
        guard !chunk.isEmpty else {
            throw .unreadable(oid, "git cat-file --batch avsluttet før svaret var helt")
        }
        buffer += chunk
    }

    /// Det som er tilgjengelig på stdout, eller tomme bytes ved slutten.
    private func read() throws(GitError) -> Data {
        var chunk = [UInt8](repeating: 0, count: 65_536)
        while true {
            let count = Darwin.read(output.fileDescriptor, &chunk, chunk.count)
            if count >= 0 { return Data(chunk.prefix(count)) }
            if errno == EINTR { continue }
            throw .commandFailed(args: ["cat-file", "--batch"], exitCode: -1, stderr: String(cString: strerror(errno)))
        }
    }
}

/// Hodet i svaret fra `git cat-file --batch` for en blob: `<oid> blob <størrelse>`. Det kan bare lages
/// gjennom kontrollen, så en `BatchHeader` har alltid id-en som ble spurt etter, typen blob og en
/// størrelse som kan leses. Kontrollene kommer i denne rekkefølgen: formen og id-en, typen, størrelsen.
struct BatchHeader {
    /// Antallet bytes i blobben, uten LF-en etter dem.
    let size: Int

    init(_ line: Data, for oid: GitObjectID) throws(GitError) {
        let fields = line.split(separator: 0x20, omittingEmptySubsequences: false)
        guard fields.count == 3, GitObjectID(fields[0]) == oid else {
            throw .unreadable(oid, "uventet svar `\(GitPath.escaped(line))`")
        }
        guard fields[1].elementsEqual("blob".utf8) else {
            throw .unreadable(oid, "er ikke en blob (`\(GitPath.escaped(fields[1]))`)")
        }
        guard let size = Self.size(fields[2]) else {
            throw .unreadable(oid, "uventet størrelse i `\(GitPath.escaped(line))`")
        }
        self.size = size
    }

    /// Bare sifre, og mindre enn `Int.max`, så bytene og LF (`size + 1`) kan telles.
    private static func size(_ field: Data) -> Int? {
        guard !field.isEmpty, field.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }),
              let size = Int(String(decoding: field, as: UTF8.self)), size < Int.max else {
            return nil
        }
        return size
    }
}

extension GitError {
    /// Feilen for `oid` fra `git cat-file --batch`. Stderr er ikke med, fordi den leses i en egen tråd
    /// til prosessen avslutter.
    static func unreadable(_ oid: GitObjectID, _ reason: String) -> GitError {
        .unreadableObject(object: oid.rawValue, reason: reason)
    }
}
