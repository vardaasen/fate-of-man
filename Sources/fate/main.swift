import Foundation

func printError(_ message: String) {
    FileHandle.standardError.write(Data((message + "\n").utf8))
}

func run(_ args: [String]) -> Int32 {
    let command: any FateCommand
    do throws(UsageError) {
        command = try Arguments.parse(args)
    } catch {
        printError("fate: \(error.message)\n\n\(Arguments.usage)")
        return 2
    }
    return command.run()
}

exit(run(Array(CommandLine.arguments.dropFirst())))
