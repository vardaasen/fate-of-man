import FateCore
import Foundation

/// Målet som `fate gate` skal kontrollere. Ref-navn oppløses til `CommitOID` før `GateInput` bygges.
enum GateTarget: Equatable {
    case range(base: String, head: String)
    case branch(name: String)
}

/// Valg for `fate gate`. `--main` er alltid påkrevd.
struct GateOptions: Equatable {
    var target: GateTarget
    var main: String
    var repo: String?
    var format: OutputFormat = .text
}

/// `fate gate <base>..<head>|<gren> --main <ref> [--repo <katalog>] [--json]`
enum GateCommand {
    static func run(_ options: GateOptions) -> Int32 {
        let start = options.repo ?? FileManager.default.currentDirectoryPath
        let input: GateInput
        do throws(GitError) {
            let root = try GitRunner.repoRoot(from: start, environment: .isolated)
            let runner = GitRunner(repo: root, environment: .isolated)
            let mainOID = try runner.resolveCommit(options.main)
            let baseOID: CommitOID
            let headOID: CommitOID
            switch options.target {
            case .range(let baseRef, let headRef):
                baseOID = try runner.resolveCommit(baseRef)
                headOID = try runner.resolveCommit(headRef)
            case .branch(let branchRef):
                headOID = try runner.resolveCommit(branchRef)
                baseOID = try runner.mergeBase(mainOID, headOID)
            }
            input = try loadInput(runner: runner, baseOID: baseOID, headOID: headOID, mainOID: mainOID)
        } catch {
            printError("fate gate: \(error.message)")
            return 2
        }

        let report = GateEngine.evaluate(input)
        if options.format == .json {
            print(JSONOutput.render(Envelope(command: "gate", ok: report.passed, diagnostics: [], data: GateData(report))))
        } else {
            print(TextOutput.gate(report))
        }
        return report.passed ? 0 : 1
    }

    /// Bygger komplett `GateInput` fra oppløste commit-OID-er (gjenbrukes av `fate merge`). Filene i
    /// trærne leses med én `git cat-file --batch`, som avsluttes før funksjonen returnerer, også ved feil.
    static func loadInput(
        runner: GitRunner,
        baseOID: CommitOID,
        headOID: CommitOID,
        mainOID: CommitOID
    ) throws(GitError) -> GateInput {
        let objects = try GitObjectReader(runner: runner)
        defer { objects.stop() }
        let input = try loadInput(runner: runner, objects: objects, baseOID: baseOID, headOID: headOID, mainOID: mainOID)
        try objects.finish()
        return input
    }

    private static func loadInput(
        runner: GitRunner,
        objects: GitObjectReader,
        baseOID: CommitOID,
        headOID: CommitOID,
        mainOID: CommitOID
    ) throws(GitError) -> GateInput {
        let basePlan = try runner.planSnapshot(at: baseOID, objects: objects)
        let headPlan = try runner.planSnapshot(at: headOID, objects: objects)
        let mainPlan = try runner.planSnapshot(at: mainOID, objects: objects)
        let changes = try runner.diffChanges(base: baseOID, head: headOID, objects: objects)
        let entries = try runner.revListWithParents(base: baseOID, head: headOID)
        var commits: [CommitDiff] = []
        commits.reserveCapacity(entries.count)
        for entry in entries {
            let commitChanges = entry.parentCount > 1 ? [] : try runner.commitChanges(at: entry.oid, objects: objects)
            commits.append(CommitDiff(oid: entry.oid, parentCount: entry.parentCount, changes: commitChanges))
        }
        let content = try loadContent(runner: runner, objects: objects, baseOID: baseOID, headOID: headOID)
        return GateInput(
            baseOID: baseOID,
            headOID: headOID,
            mainOID: mainOID,
            basePlan: basePlan,
            headPlan: headPlan,
            mainPlan: mainPlan,
            changes: changes,
            commits: commits,
            content: content
        )
    }

    /// Fate-innholdet for CB-reglene. CB1–CB5 leser deklarasjonen på base: bryter grenen CB0, eller
    /// finnes ingen deklarasjon, leses ingen logger. Kan deklarasjonen på base ikke leses, eller kan
    /// kontrollen av head ikke lese git-treet, feiler gaten lukket med en lesefeil (exit 2).
    private static func loadContent(runner: GitRunner, objects: GitObjectReader, baseOID: CommitOID, headOID: CommitOID) throws(GitError) -> GateContent {
        let path = ContentChecker.declarationName
        switch DeclarationComparison(
            base: try runner.treeEntry(at: baseOID, path: path, objects: objects),
            head: try runner.treeEntry(at: headOID, path: path, objects: objects)
        ) {
        case .absent:
            return .none
        case .changed(let change):
            return .declarationChanged(change)
        case .same(let bytes):
            switch ContentDeclaration.parse([UInt8](bytes), file: path) {
            case .success(let declaration):
                func tree(_ oid: CommitOID) throws(GitError) -> ContentTree {
                    var structure: [String: TreeEntry] = [:]
                    for path in ContentTree.structurePaths(declaration) {
                        structure[path] = try runner.treeEntry(at: oid, path: path, objects: objects)
                    }
                    return ContentTree(
                        logs: try runner.logTree(at: oid, dir: declaration.logDir, objects: objects),
                        files: try runner.contentFiles(at: oid, dirs: declaration.types.flatMap(\.dirs), objects: objects),
                        structure: structure
                    )
                }
                let head = try tree(headOID)
                let headCheck: HeadCheck
                do throws(ReadError) {
                    headCheck = try HeadCheck.read(head, logDir: declaration.logDir)
                } catch {
                    throw .unreadableContent(oid: headOID, path: error.path, reason: error.message)
                }
                return .declared(declaration, base: try tree(baseOID), head: head, headCheck: headCheck)
            case .failure(let violations):
                throw .invalidDeclaration(oid: baseOID, path: path, reasons: violations.diagnostics.map(\.message))
            }
        }
    }
}
