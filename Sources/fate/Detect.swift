import FateCore
import Foundation

/// `fate detect`: aldri blokkerende. Varsel og stillhet gir begge exit 0; bare bruksfeil gir 2.
enum DetectCommand {
    struct DetectData: Encodable {
        let result: String
        let repo: String?
        let warning: String?
        let drift: [ContractDrift]

        func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(result, forKey: .result)
            try c.encode(repo, forKey: .repo)
            try c.encode(warning, forKey: .warning)
            try c.encode(drift, forKey: .drift)
        }

        private enum CodingKeys: String, CodingKey { case result, repo, warning, drift }
    }

    static func detect(_ directory: String) -> DetectResult {
        let start = URL(fileURLWithPath: directory).standardizedFileURL.path(percentEncoded: false)
        return Detector.detect(start: start)
    }

    static func run(directory: String, format: OutputFormat) -> Int32 {
        let result = detect(directory)
        if format == .json {
            let data = DetectData(result: result.code, repo: result.repo, warning: result.warning, drift: result.drift)
            print(JSONOutput.render(Envelope(command: "detect", ok: result.warning == nil, diagnostics: [], data: data)))
        } else if let warning = result.warning {
            print(warning)
        }
        return 0
    }

    /// Katalogen kommer fra hook-JSON, ellers prosessens arbeidskatalog. Alltid exit 0.
    static func runHook(_ harness: DetectHarness, stdin: Data) -> Int32 {
        let directory = DetectHarness.directory(fromHookInput: stdin) ?? FileManager.default.currentDirectoryPath
        if let out = harness.render(detect(directory).warning) { print(out) }
        return 0
    }
}
