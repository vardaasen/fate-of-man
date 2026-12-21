import Foundation
import Testing
@testable import FateCore

/// Argumentene til `fate` og det kommandoen gjør med dem: hjelpeteksten, bruksfeilene (melding,
/// hjelpetekst og exit 2) og at verdiene i flaggene og standardstiene kommer fram.
@Suite("CLI: argumentene til fate")
struct CLIArgumentsTests {
    static let help = readText(repoRoot.appending(path: "Tests/FateCoreTests/Golden/cli/help.txt"))

    func fate(_ args: [String], cwd: String? = nil, env: [String: String]? = nil) throws -> (exitCode: Int32, stdout: String, stderr: String) {
        try runProcess(findFateBinary().path(percentEncoded: false), args, cwd: cwd, extraEnv: env)
    }

    @Test(arguments: [[], ["help"], ["-h"], ["--help"]])
    func hjelpetekstenErLikForAlleFormene(_ args: [String]) throws {
        let res = try fate(args)
        #expect(res.exitCode == 0)
        #expect(res.stdout == Self.help)
        #expect(res.stderr.isEmpty)
    }

    /// Hver bruksfeil gir meldingen, en tom linje og hjelpeteksten på stderr, og exit 2. Når to feil
    /// finnes samtidig, er det den første i rekkefølgen til tolkeren som meldes.
    static let usageErrors: [(args: [String], message: String)] = [
        (["finnes"], "ukjent kommando `finnes`"),
        (["check", "--mermaid"], "ukjent flagg `--mermaid` for `check`"),
        (["check", "a", "b"], "`check` tar maks ett argument"),
        (["front", "--mermaid"], "ukjent flagg `--mermaid` for `front`"),
        (["hasse", "--json", "--mermaid"], "--json og --mermaid kan ikke kombineres"),
        (["content"], "`content` krever en underkommando (check)"),
        (["content", "sjekk"], "ukjent underkommando `sjekk` for `content`"),
        (["content", "check", "--json", "--json"], "--json er gitt flere ganger for `content check`"),
        (["content", "check", "--mermaid"], "ukjent flagg `--mermaid` for `content check`"),
        (["scan", "--pool"], "--pool krever en verdi"),
        (["scan", "--pool", "--json"], "--pool krever en verdi"),
        (["scan", "--pool", "a", "--pool", "b"], "--pool er gitt flere ganger"),
        (["scan", "--profile", "--pool"], "--pool krever en verdi"),
        (["scan", "--mermaid"], "ukjent flagg `--mermaid` for `scan`"),
        (["guard"], "`guard` krever enten --harness <navn> eller --git staged|tracked"),
        (["guard", "--harness", "claude", "--git", "staged"], "`guard` krever enten --harness <navn> eller --git staged|tracked"),
        (["guard", "--git", "alle"], "--git tar staged eller tracked"),
        (["guard", "--harness", "claude", "x"], "ukjent argument `x` for `guard`"),
        (["guard", "--git", "--harness"], "--harness krever en verdi"),
        (["gate", "main"], "`gate` krever --main <ref>"),
        (["gate", "--repo"], "`gate` krever --main <ref>"),
        (["gate", "--main", "m"], "`gate` krever nøyaktig ett mål (<base>..<head> eller <gren>)"),
        (["gate", "a", "b", "--main", "m"], "`gate` krever nøyaktig ett mål (<base>..<head> eller <gren>)"),
        (["gate", "a", "--main", "m", "--x"], "ukjent flagg `--x` for `gate`"),
        (["gate", "--main", "m", "--json", "--json"], "--json er gitt flere ganger for `gate`"),
        (["gate", "a...b", "--main", "m"], "`gate` bruker to punktum (<base>..<head>), ikke tre"),
        (["gate", "a..", "--main", "m"], "ugyldig commit-spenn `a..` (forventet <base>..<head>)"),
        (["gate", "..b", "--main", "m"], "ugyldig commit-spenn `..b` (forventet <base>..<head>)"),
        (["gate", "a..b..c", "--main", "m"], "ugyldig commit-spenn `a..b..c` (forventet <base>..<head>)"),
        (["merge"], "`merge` krever nøyaktig ett grennavn"),
        (["merge", "a", "b"], "`merge` krever nøyaktig ett grennavn"),
        (["merge", "a", "--x"], "ukjent flagg `--x` for `merge`"),
        (["merge", "--json", "--json"], "--json er gitt flere ganger for `merge`"),
        (["merge", "a", "--from"], "--from krever en verdi"),
        (["init"], "`init` krever --profile <navn>"),
        (["init", "--profile", "p", "--x"], "ukjent argument `--x` for `init`"),
        (["init", "--profile", "p", "x"], "ukjent argument `x` for `init`"),
        (["init", "--profile", "p", "--force", "--force"], "et flagg er gitt flere ganger for `init`"),
        (["detect", "--harness", "claude", "."], "`detect --harness` tar ingen andre argumenter (katalogen kommer fra hook-JSON)"),
        (["detect", "--mermaid"], "ukjent flagg `--mermaid` for `detect`"),
        (["detect", "a", "b"], "`detect` tar maks ett argument"),
        (["tui", "--ascii", "--ascii"], "--ascii er gitt flere ganger"),
        (["tui", "--json"], "ukjent flagg `--json` for `tui`"),
        (["tui", "--x"], "ukjent flagg `--x` for `tui`"),
        (["tui", "a", "b", "--ascii", "--ascii"], "`tui` tar maks ett argument"),
    ]

    @Test(arguments: usageErrors.indices)
    func bruksfeilGirMeldingenOgHjelpeteksten(_ index: Int) throws {
        let (args, message) = Self.usageErrors[index]
        let temp = try TempDir("fate-cli-args")
        let res = try fate(args, cwd: temp.path)
        #expect(res.exitCode == 2, "\(args)")
        #expect(res.stdout.isEmpty, "\(args)")
        #expect(res.stderr == "fate: \(message)\n\n\(Self.help)", "\(args)")
    }

    /// Uten sti bruker check `plan`, og scan og detect bruker `.`: utdataene er de samme som med stien.
    @Test(arguments: [(["check"], "plan"), (["scan", "--json"], "."), (["detect", "--json"], ".")])
    func standardstienErDenSammeSomÅGiDen(_ args: [String], _ path: String) throws {
        let repo = try TempRepo.healthy()
        try repo.write(".git/HEAD", "ref: refs/heads/main\n")
        try repo.remove("CLAUDE.md")
        let implicit = try fate(args, cwd: repo.path)
        let explicit = try fate(args + [path], cwd: repo.path)
        #expect(!implicit.stdout.isEmpty)
        #expect(implicit.exitCode == explicit.exitCode)
        #expect(implicit.stdout == explicit.stdout)
        #expect(implicit.stderr == explicit.stderr)
    }

    /// check, front og hasse skriver teksten for planen, og `--mermaid` gir det `Mermaid` lager.
    @Test func checkFrontOgHasseSkriverTekstenForPlanen() throws {
        let repo = try TempRepo()
        try repo.write("plan/01-a.md", planFile("A-1", approved: true))
        try repo.write("plan/02-b.md", planFile("A-2", deps: ["A-1"]))
        let graph = try #require(try PlanChecker.check(at: repo.path + "/plan").graph)
        let cases: [([String], String)] = [
            (["check"], """
            ok    plan/01-a.md  A-1  backlog, approved
            ok    plan/02-b.md  A-2  backlog, ikke approved
            2 filer, 0 brudd (regler: F, I1, G1, G2, G3, G4, G5)
            """),
            (["front"], """
            Executable (agent kan arbeide):
              A-1  backlog  A-1
            Eligible, men ikke Executable (venter på menneske-godkjenning eller er paused):
              –
            """),
            (["hasse"], """
            Topologisk rekkefølge:
              A-1  A-1
              A-2  A-2
            Hasse-kanter (avhengighet → avhengig):
              A-1 → A-2
            """),
            (["hasse", "--mermaid"], Mermaid.render(graph)),
        ]
        for (args, expected) in cases {
            let res = try fate(args, cwd: repo.path)
            #expect(res.exitCode == 0, "\(args)")
            #expect(res.stdout == expected + "\n", "\(args)")
        }
    }

    /// check skriver bruddene på stdout; front og hasse skriver dem på stderr. Exit 1 for alle tre.
    @Test func ugyldigPlanGirExit1OgFeilenePåRiktigStrøm() throws {
        let repo = try TempRepo()
        try repo.write("plan/01-a.md", planFile("A-1", status: "done"))
        let violation = "      [I1] plan/01-a.md: I1: status `done` krever approved: true (linje 6)\n"
        let check = try fate(["check"], cwd: repo.path)
        #expect(check.exitCode == 1)
        #expect(check.stdout == "FEIL  plan/01-a.md\n" + violation
            + "1 filer, 1 brudd (regler: F, I1); ikke sjekket: G1, G2, G3, G4, G5\n")
        for command in ["front", "hasse"] {
            let res = try fate([command], cwd: repo.path)
            #expect(res.exitCode == 1, "\(command)")
            #expect(res.stdout.isEmpty, "\(command)")
            #expect(res.stderr == "Plan-katalogen bryter reglene; kjør `fate check` for detaljer:\n" + violation, "\(command)")
        }
    }

    @Test func lesefeilOgFilIStedetForKatalogGirExit2() throws {
        let repo = try TempRepo()
        try repo.write("plan/01-a.md", planFile("A-1"))
        let missing = try fate(["check", "finnes-ikke"], cwd: repo.path)
        #expect(missing.exitCode == 2)
        #expect(missing.stdout.isEmpty)
        #expect(missing.stderr.hasPrefix("fate: finnes-ikke: "))
        for command in ["front", "hasse"] {
            let res = try fate([command, "plan/01-a.md"], cwd: repo.path)
            #expect(res.exitCode == 2, "\(command)")
            #expect(res.stderr == "fate: `\(command)` krever en plan-katalog, ikke `plan/01-a.md`\n", "\(command)")
        }
    }

    /// `--profile` uten `--pool` bruker FATE_POOL.
    @Test func scanBrukerFatePoolNårPoolMangler() throws {
        let repo = try TempRepo.healthy()
        let pool = repoRoot.appending(path: "pool").path(percentEncoded: false)
        let res = try fate(["scan", "--profile", "finnes-ikke", "."], cwd: repo.path, env: ["FATE_POOL": pool])
        #expect(res.exitCode == 2)
        #expect(res.stderr == "fate: ukjent profil `finnes-ikke`; finnes: fler-agent, lett, solo-ux\n")
    }

    @Test func ukjentHarnessGirExit2() throws {
        let guardRes = try fate(["guard", "--harness", "x"])
        #expect(guardRes.exitCode == 2)
        #expect(guardRes.stdout.isEmpty)
        #expect(guardRes.stderr == "BLOKKERT (fate guard): ukjent harness `x` (kjente: claude, agy, copilot) – feiler lukket\n")
        let detect = try fate(["detect", "--harness", "x"])
        #expect(detect.exitCode == 2)
        #expect(detect.stderr == "fate: ukjent harness `x` for `detect` (kjente: claude, copilot, agy)\n")
    }

    /// `--repo` gjelder framfor `cwd` i hook-JSON, og et blokkert kall meldes på stderr.
    @Test func guardBrukerRepoFraFlaggetOgMelderBlokkeringen() throws {
        let repo = try guardRepo(executable: true)
        let elsewhere = try TempDir("fate-cli-guard")
        let payload = claudePayload("Write", ["file_path": repo.path + "/src/a.swift", "content": "x"], cwd: elsewhere.path)
        let exe = try findFateBinary().path(percentEncoded: false)
        let (allowed, _) = try run(exe, ["guard", "--harness", "claude", "--repo", repo.path], stdin: payload)
        #expect(allowed == 0)
        let (blocked, stderr) = try run(exe, ["guard", "--harness", "claude"], stdin: payload)
        #expect(blocked == 2)
        #expect(stderr.hasPrefix("BLOKKERT"), "\(stderr)")
    }
    /// Uten katalog leter detect fra arbeidskatalogen, ikke fra `plan`: her er bare `plan/` et git-repo.
    @Test func detectUtenKatalogBrukerArbeidskatalogen() throws {
        let temp = try TempDir("fate-cli-detect")
        try FileManager.default.createDirectory(at: temp.url.appending(path: "plan/.git"), withIntermediateDirectories: true)
        let implicit = try fate(["detect"], cwd: temp.path)
        let plan = try fate(["detect", "plan"], cwd: temp.path)
        #expect(implicit.exitCode == 0)
        #expect(implicit.stdout.isEmpty)
        #expect(!plan.stdout.isEmpty)
    }

    /// `--force` gjør en eksisterende fil som er ulik malen, til en overskriving i stedet for skip.
    @Test(arguments: [([String](), "skip"), (["--force"], "overwrite")])
    func initForceOverskriverEksisterendeFil(_ flags: [String], _ action: String) throws {
        let repo = try GitTestRepoForInit()
        try repo.write("AGENTS.md", "x\n")
        let pool = repoRoot.appending(path: "pool").path(percentEncoded: false)
        let res = try fate(["init", "--profile", "lett", "--pool", pool, "--dry-run", "--json"] + flags, cwd: repo.path)
        let json = try #require(try JSONSerialization.jsonObject(with: Data(res.stdout.utf8)) as? [String: Any])
        let actions = try #require((json["data"] as? [String: Any])?["actions"] as? [[String: Any]])
        let agents = try #require(actions.first { $0["path"] as? String == "AGENTS.md" })
        #expect(agents["action"] as? String == action, "\(res.stdout)")
    }
}
