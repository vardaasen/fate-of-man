import FateCore
import Foundation

/// Hvor agentgrenen hentes fra i `fate merge`.
enum MergeSource: Equatable {
    case localBranch(String)
    case external(source: String, branch: String)

    var branchName: String {
        switch self {
        case .localBranch(let b): b
        case .external(_, let b): b
        }
    }
}

/// Valg for `fate merge`.
struct MergeOptions: Equatable {
    var source: MergeSource
    var repo: String?
    var format: OutputFormat = .text
}

/// Årsaker til at `fate merge` stopper før eller uten regelbrudd i `GateEngine`.
enum MergeBlockReason: String, Sendable, Equatable, Codable {
    case detachedHead = "detached-head"
    case dirtyWorkingTree = "dirty-working-tree"
    case notFastForward = "not-fast-forward"
    case mainMoved = "main-moved"
    case sameBranch = "same-branch"
    case nothingToMerge = "nothing-to-merge"
}

/// Typestate-plan som binder `expectedMainOID`, `targetOID` og et `GatePassWitness` fra `GateEngine`.
/// Kan bare opprettes når beviset matcher nøyaktig de revisjonene som skal fast-forwardes.
struct MergePlan: Sendable, Equatable {
    let mainBranch: String
    let expectedMainOID: CommitOID
    let targetOID: CommitOID
    let witness: GatePassWitness

    init?(mainBranch: String, expectedMainOID: CommitOID, targetOID: CommitOID, witness: GatePassWitness) {
        guard witness.baseOID == expectedMainOID,
              witness.headOID == targetOID,
              witness.mainOID == expectedMainOID else {
            return nil
        }
        self.mainBranch = mainBranch
        self.expectedMainOID = expectedMainOID
        self.targetOID = targetOID
        self.witness = witness
    }
}

/// Utfallet av `fate merge`.
enum MergeOutcome {
    case merged(mainBranch: String, from: CommitOID, to: CommitOID, commitsMerged: Int, filesChanged: Int)
    case rejected(mainBranch: String, report: GateReport)
    case blocked(reason: MergeBlockReason, message: String)

    var ok: Bool {
        if case .merged = self { true } else { false }
    }
}

/// `fate merge <gren> [--from <klone-eller-remote>] [--repo <katalog>] [--json]`
enum MergeCommand {
    static func run(_ options: MergeOptions) -> Int32 {
        let start = options.repo ?? FileManager.default.currentDirectoryPath
        let outcome: MergeOutcome
        do throws(GitError) {
            let root = try GitRunner.repoRoot(from: start, environment: .isolated)
            let runner = GitRunner(repo: root, environment: .isolated)
            outcome = try execute(options, runner: runner)
        } catch {
            printError("fate merge: \(error.message)")
            return 2
        }

        if options.format == .json {
            print(JSONOutput.render(Envelope(command: "merge", ok: outcome.ok, diagnostics: [], data: MergeData(outcome))))
        } else {
            print(TextOutput.merge(outcome))
        }
        return outcome.ok ? 0 : 1
    }

    /// `refs/heads/<gren>` og `<gren>` er samme gren.
    private static func shortBranchName(_ name: String) -> String {
        let prefix = "refs/heads/"
        return name.hasPrefix(prefix) ? String(name.dropFirst(prefix.count)) : name
    }

    private static func execute(_ options: MergeOptions, runner: GitRunner) throws(GitError) -> MergeOutcome {
        guard let mainBranch = try runner.currentBranch() else {
            return .blocked(
                reason: .detachedHead,
                message: "HEAD er detached; sjekk ut hovedgrenen før `fate merge`."
            )
        }

        guard shortBranchName(options.source.branchName) != mainBranch else {
            return .blocked(
                reason: .sameBranch,
                message: "\(mainBranch) er grenen som er sjekket ut, og `fate merge` fast-forwarder grenen som er sjekket ut; den må være hovedgrenen, ikke grenen som skal merges."
            )
        }

        guard try runner.isWorkingTreeClean() else {
            return .blocked(
                reason: .dirtyWorkingTree,
                message: "arbeidstreet har ucommittete endringer; rydd opp før `fate merge`."
            )
        }

        let expectedMainOID = try runner.resolveCommit("HEAD")
        let targetOID: CommitOID
        switch options.source {
        case .localBranch(let branch):
            targetOID = try runner.resolveCommit(branch)
        case .external(let source, let branch):
            targetOID = try runner.fetchBranch(from: source, branch: branch)
        }

        // Samme commit eller en forfar til hovedgrenen: grenen har ingen commits utover den.
        guard try !runner.isAncestor(targetOID, of: expectedMainOID) else {
            return .blocked(
                reason: .nothingToMerge,
                message: "agentgrenen \(options.source.branchName) (\(targetOID.short)) har ingen commits utover \(mainBranch) (\(expectedMainOID.short)); ingenting å merge."
            )
        }

        guard try runner.isAncestor(expectedMainOID, of: targetOID) else {
            return .blocked(
                reason: .notFastForward,
                message: "agentgrenen (\(targetOID.short)) er ikke fast-forward fra \(mainBranch) (\(expectedMainOID.short)); rebase agentgrenen på \(mainBranch) først."
            )
        }

        let input = try GateCommand.loadInput(
            runner: runner,
            baseOID: expectedMainOID,
            headOID: targetOID,
            mainOID: expectedMainOID
        )
        let report = GateEngine.evaluate(input)

        switch report.decision {
        case .reject:
            return .rejected(mainBranch: mainBranch, report: report)

        case .pass(let witness):
            guard let plan = MergePlan(
                mainBranch: mainBranch,
                expectedMainOID: expectedMainOID,
                targetOID: targetOID,
                witness: witness
            ) else {
                return .blocked(
                    reason: .mainMoved,
                    message: "beviset fra grensekontrollen samsvarer ikke med revisjonene; avbryter uten å merge."
                )
            }

            // Enkel kontroll rett før fast-forward: hovedgrenen og arbeidstreet må være urørt.
            let currentBranch = try runner.currentBranch()
            let currentMainOID = try runner.resolveCommit("HEAD")
            guard currentBranch == plan.mainBranch, currentMainOID == plan.expectedMainOID else {
                return .blocked(
                    reason: .mainMoved,
                    message: "hovedgrenen \(plan.mainBranch) flyttet seg mellom gate og merge (forventet \(plan.expectedMainOID.short), fant \(currentMainOID.short)); avbryter uten å merge."
                )
            }
            guard try runner.isWorkingTreeClean() else {
                return .blocked(
                    reason: .dirtyWorkingTree,
                    message: "arbeidstreet ble endret mellom gate og merge; avbryter uten å merge."
                )
            }

            try runner.mergeFastForward(plan.targetOID)
            return .merged(
                mainBranch: plan.mainBranch,
                from: plan.expectedMainOID,
                to: plan.targetOID,
                commitsMerged: report.commitsChecked,
                filesChanged: report.filesChanged
            )
        }
    }
}
