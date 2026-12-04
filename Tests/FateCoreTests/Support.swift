import Foundation

/// Repo-roten, utledet fra denne filens plassering ved kjøring (ingen hardkodet maskinsti).
let repoRoot: URL = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent() // FateCoreTests
    .deletingLastPathComponent() // Tests
    .deletingLastPathComponent() // rot

let examplesDir = repoRoot.appending(path: "docs/schema/examples")

/// `*.md`-filer direkte under en katalog (ikke underkataloger), sortert.
func markdownFiles(in dir: URL) -> [URL] {
    let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path(percentEncoded: false))) ?? []
    return names.filter { $0.hasSuffix(".md") }.sorted().map { dir.appending(path: $0) }
}

func readText(_ url: URL) -> String {
    (try? String(contentsOf: url, encoding: .utf8)) ?? ""
}
