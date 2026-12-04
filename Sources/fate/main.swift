import FateCore
import Foundation

func printError(_ message: String) {
    FileHandle.standardError.write(Data((message + "\n").utf8))
}

func run(_ args: [String]) -> Int32 {
    let command: Command
    do throws(UsageError) {
        command = try Arguments.parse(args)
    } catch {
        printError("fate: \(error.message)\n\n\(Arguments.usage)")
        return 2
    }

    switch command {
    case .help:
        print(Arguments.usage)
        return 0

    case .check(let path, let json):
        let report: CheckReport
        do throws(ReadError) {
            report = try PlanChecker.checkFiles(at: path)
        } catch {
            printError("fate: \(error.path): \(error.message)")
            return 2
        }
        if json {
            print(JSONOutput.render(Envelope(command: "check", ok: report.ok,
                                             diagnostics: report.diagnostics, data: CheckData(report))))
        } else {
            print(TextOutput.check(report))
        }
        return report.ok ? 0 : 1
    }
}

exit(run(Array(CommandLine.arguments.dropFirst())))
