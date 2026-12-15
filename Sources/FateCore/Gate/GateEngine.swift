import Foundation

// Ren diff-motor for grensekontroll i git (`fate gate` og `fate merge`, ADR-005 / FOM-16).
// Samler alle brudd i stedet for å stoppe på første nekt.

public enum GateEngine {
    /// Evaluerer hele `base..head` som rent agentarbeid mot gjeldende hovedgren (`mainPlan`).
    ///
    /// - `protect-approved`, `no-machine-paths` og statusoverganger (`protect-done` /
    ///   `illegal-agent-transition`) sjekkes på hver enkelt commit i `input.commits` mot `basePlan`
    ///   (pluss nettodiff som sikkerhetsnett dersom en sti ikke allerede ble fanget).
    /// - `plan-deleted`, `plan-invalid` og `executable-node` sjekkes på nettodiffen og øyeblikksbildene.
    public static func evaluate(_ input: GateInput) -> GateReport {
        let plans = PlanContext(input)

        // 0. CB-reglene for fate-innhold.
        var violations = checkContent(input.content)

        // 1. Per commit: lineær historikk og sjekkene for endringer mot base.
        let perCommit = checkCommits(input.commits, plans: plans)
        violations += perCommit.violations

        // 2. Nettodiff: sikkerhetsnett for stiene kontrollen per commit ikke fanget, pluss sletting av plan-filer.
        violations += checkNetDiff(input, plans: plans, skipping: perCommit.flagged)

        // 3. plan-invalid ved head (via PlanChecker).
        violations += checkHeadPlan(input.headPlan)

        // 4. executable-node som snittet av base og main ved endringer utenfor plan/*.md.
        if input.changes.contains(where: { !GuardEngine.isPlanFile($0.path) }),
           let v = checkExecutableIntersection(
               baseGraph: plans.baseGraph,
               mainGraph: plans.mainGraph,
               baseOID: input.baseOID,
               mainOID: input.mainOID
           ) {
            violations.append(v)
        }

        return report(input, violations)
    }

    private static func report(_ input: GateInput, _ violations: [GateViolation]) -> GateReport {
        let decision: GateDecision = violations.isEmpty
            ? .pass(GatePassWitness(baseOID: input.baseOID, headOID: input.headOID, mainOID: input.mainOID))
            : .reject(violations)

        return GateReport(
            baseOID: input.baseOID,
            headOID: input.headOID,
            mainOID: input.mainOID,
            commitsChecked: input.commits.count,
            filesChanged: input.changes.count,
            decision: decision
        )
    }

    // MARK: - Sjekkene for endringer: per commit og i nettodiffen

    /// Det sjekkene for endringer leser fra `plan/`: øyeblikksbildet på base og grafene på base og
    /// hovedgrenen.
    private struct PlanContext {
        let basePlan: PlanSnapshot
        let baseGraph: GraphLoad
        let mainGraph: GraphLoad
        let baseOID: CommitOID
        let mainOID: CommitOID

        init(_ input: GateInput) {
            basePlan = input.basePlan
            baseGraph = GateEngine.loadGraph(input.basePlan)
            mainGraph = GateEngine.loadGraph(input.mainPlan)
            baseOID = input.baseOID
            mainOID = input.mainOID
        }
    }

    /// Stiene som har brudd på hver av de tre sjekkene for endringer.
    private struct FlaggedPaths {
        var approved: Set<String> = []
        var machinePaths: Set<String> = []
        var transitions: Set<String> = []

        mutating func formUnion(_ other: FlaggedPaths) {
            approved.formUnion(other.approved)
            machinePaths.formUnion(other.machinePaths)
            transitions.formUnion(other.transitions)
        }
    }

    /// Kontrollen per commit. Hver commit sjekkes for seg, også for en sti en tidligere commit har brudd
    /// på. En merge-commit gir `linear-history`, og endringene i den sjekkes bare i nettodiffen.
    /// Svaret har bruddene og stiene som fikk brudd, som nettodiffen hopper over.
    private static func checkCommits(
        _ commits: [CommitDiff],
        plans: PlanContext
    ) -> (violations: [GateViolation], flagged: FlaggedPaths) {
        var violations: [GateViolation] = []
        var flagged = FlaggedPaths()
        for commit in commits {
            guard !commit.isMerge else {
                violations.append(GateViolation(
                    rule: .linearHistory,
                    path: nil,
                    commit: commit.oid,
                    message: "agentgrenen må være lineær; rebase på hovedgrenen"
                ))
                continue
            }
            for change in commit.changes.sorted(by: { $0.path < $1.path }) {
                let found = checkChange(change, commit: commit.oid, plans: plans, skipping: FlaggedPaths())
                violations += found.violations
                flagged.formUnion(found.flagged)
            }
        }
        return (violations, flagged)
    }

    /// Nettodiffen, sti for sti: de samme sjekkene for endringer, utenom det kontrollen per commit eller
    /// en tidligere sti i nettodiffen har funnet, og `plan-deleted` for en slettet plan-fil. Til slutt
    /// `plan-deleted` for en plan-fil på base som mangler på head uten å være slettet i diffen.
    private static func checkNetDiff(
        _ input: GateInput,
        plans: PlanContext,
        skipping perCommit: FlaggedPaths
    ) -> [GateViolation] {
        var violations: [GateViolation] = []
        var flagged = perCommit
        var deletedPlanPaths: Set<String> = []
        for change in input.changes.sorted(by: { $0.path < $1.path }) {
            let found = checkChange(change, commit: nil, plans: plans, skipping: flagged)
            violations += found.violations
            flagged.formUnion(found.flagged)
            if GuardEngine.isPlanFile(change.path), case .deleted = change.kind {
                deletedPlanPaths.insert(change.path)
                violations.append(planDeleted(change.path))
            }
        }
        // Konsistenssjekk: filer i basePlan som mangler i headPlan telles også som slettet.
        for path in input.basePlan.files.keys.sorted() where GuardEngine.isPlanFile(path) {
            if input.headPlan.files[path] == nil, !deletedPlanPaths.contains(path) {
                violations.append(planDeleted(path))
            }
        }
        return violations
    }

    /// `protect-approved`, `no-machine-paths` og statusovergangen for én endring. En regel stien allerede
    /// har brudd på i `skipping`, sjekkes ikke. Svaret har bruddene og reglene stien fikk brudd på.
    private static func checkChange(
        _ change: FileChange,
        commit: CommitOID?,
        plans: PlanContext,
        skipping: FlaggedPaths
    ) -> (violations: [GateViolation], flagged: FlaggedPaths) {
        let path = change.path
        var violations: [GateViolation] = []
        var flagged = FlaggedPaths()
        if !skipping.approved.contains(path),
           let v = checkProtectApproved(change, basePlan: plans.basePlan, commit: commit) {
            violations.append(v)
            flagged.approved.insert(path)
        }
        if !skipping.machinePaths.contains(path), let v = checkNoMachinePaths(change, commit: commit) {
            violations.append(v)
            flagged.machinePaths.insert(path)
        }
        if GuardEngine.isPlanFile(path), !skipping.transitions.contains(path) {
            let transitionViolations = checkPlanTransition(change, plans: plans, commit: commit)
            if !transitionViolations.isEmpty {
                violations += transitionViolations
                flagged.transitions.insert(path)
            }
        }
        return (violations, flagged)
    }

    private static func planDeleted(_ path: String) -> GateViolation {
        GateViolation(rule: .planDeleted, path: path, message: "\(path): agenten kan ikke slette plan-filer.")
    }

    // MARK: - Fate-innhold (CB)

    /// CB-reglene for fate-innholdet på grenen. CB0: deklarasjonen er lik på base og head. Uten
    /// deklarasjon på noen av sidene gjelder ingen CB-regler, og gaten gir samme resultat som før.
    /// Bryter grenen CB0, sjekkes ingen andre CB-regler, fordi de leser deklarasjonen.
    static func checkContent(_ content: GateContent) -> [GateViolation] {
        switch content {
        case .none:
            return []
        case .declarationChanged(let change):
            return [declarationViolation(change)]
        case .declared(let declaration, let base, let head, let headCheck):
            // CL1–CP på head, for id-er uten brudd på CB.
            let cb = checkDeclared(declaration, base: base, head: head)
            return cb.violations + checkHead(headCheck, flagged: cb.flagged)
        }
    }

    /// CB1–CB5 med deklarasjonen på `base`: bruddene, og id-ene, loggene og filene med brudd. En logg
    /// med brudd på en regel vurderes ikke mot de neste, så den ikke gir to brudd.
    static func checkDeclared(_ declaration: ContentDeclaration, base: ContentTree, head: ContentTree) -> (violations: [GateViolation], flagged: ContentFlags) {
        var flagged = ContentFlags(logDir: declaration.logDir)
        // CB1: hendelsene på base er uendret på head.
        let cb1 = checkLogs(base: base.logs, head: head.logs, logDir: declaration.logDir)
        // CB2: de nye hendelsene er av agentens typer, for logger som består CB1.
        let cb2 = checkNewEvents(declaration, base: base.logs, head: head.logs)
        flagged.flag(logsIn: cb1 + cb2)
        // CB3: nye innholdsfiler starter med create i create.states, for logger som består CB1 og CB2.
        let cb3 = checkNewFiles(declaration, base: base, head: head, flagged: &flagged)
        let events = newEvents(declaration, base: base.logs, head: head.logs, skipping: flagged)
        guard !events.isEmpty else { return (cb1 + cb2 + cb3, flagged) }
        let baseTexts = base.texts(declaration)
        let headTexts = head.texts(declaration)
        // CB4: ingen control på en endret fate_text, for logger som består CB1, CB2 og CB3.
        let cb4 = checkControls(events, base: baseTexts, head: headTexts)
        flagged.flag(logsIn: cb4)
        // CB5: text_hash i hver ny hendelse er avtrykket på head, for logger som består CB1–CB4.
        let cb5 = checkHashes(events, head: headTexts, skipping: flagged)
        flagged.flag(logsIn: cb5)
        return (cb1 + cb2 + cb3 + cb4 + cb5, flagged)
    }

    // MARK: - Enkeltregler

    /// CB1: for hver logg på `base` (en vanlig fil) finnes en vanlig fil med samme navn på `head`,
    /// og hendelsene på `base` er uendret der (`isEventPrefix`).
    static func checkLogs(base: LogTree, head: LogTree, logDir: String) -> [GateViolation] {
        var violations: [GateViolation] = []
        let names = base.entries.keys.sorted { $0.lexicographicallyPrecedes($1) }
        for name in names {
            guard let old = base.entries[name], old.mode.isFile else { continue }
            let path = "\(logDir)/\(String(decoding: name, as: UTF8.self))"
            let problem: String
            if let new = head.entries[name] {
                if !new.mode.isFile {
                    problem = "loggen er ikke en vanlig fil på head (modus \(new.mode.rawValue))"
                } else if !isEventPrefix(old.bytes, of: new.bytes) {
                    problem = "hendelser på base er endret eller slettet på head"
                } else {
                    continue
                }
            } else {
                problem = "loggen finnes på base, men er borte på head"
            }
            violations.append(GateViolation(
                rule: .cb1,
                path: path,
                message: "\(path): \(problem); en hendelse endres eller slettes aldri, feil rettes med en ny hendelse."
            ))
        }
        return violations
    }

    /// CB2: hver ny hendelse har `actor: agent` og er `create` når `agent` står i `create.writers`,
    /// eller `set` av et felt der `agent` står i `writers`, etter deklarasjonen på `base`. En ny linje
    /// som ikke kan leses som en hendelse for loggens id, avvises også: da kan ikke gaten vise at
    /// den er av agentens typer.
    static func checkNewEvents(_ declaration: ContentDeclaration, base: LogTree, head: LogTree) -> [GateViolation] {
        var violations: [GateViolation] = []
        for name in head.entries.keys.sorted(by: { $0.lexicographicallyPrecedes($1) }) {
            guard let new = head.entries[name], new.mode.isFile,
                  let added = addedEvents(base: base.entries[name], head: new) else { continue }
            let fileName = String(decoding: name, as: UTF8.self)
            let path = "\(declaration.logDir)/\(fileName)"
            let id = String(fileName.dropLast(".jsonl".count))
            func add(_ line: Int?, _ problem: String) {
                let at = line.map { "\(path):\($0)" } ?? path
                violations.append(GateViolation(
                    rule: .cb2,
                    path: path,
                    message: "\(at): \(problem); på en fate-agentgren kan bare hendelser med actor: agent av agentens typer legges til."
                ))
            }
            guard !added.lines.isEmpty else { continue }
            guard let type = declaration.types.first(where: { id.hasPrefix($0.idPrefix + "-") }) else {
                add(nil, "ingen type i deklarasjonen har id-prefikset til `\(id)`, så loggen har ingen `writers`")
                continue
            }
            for (offset, bytes) in added.lines.enumerated() {
                let line = added.firstLine + offset
                let event: ContentEvent
                switch ParsedContentLog.event(Array(bytes), line: line) {
                case .success(let parsed): event = parsed
                case .failure(let error):
                    add(line, "linjen er ikke en hendelse (\(error.message))")
                    continue
                }
                guard event.id == id else {
                    add(line, "hendelsen gjelder `\(event.id)`, men loggen heter \(fileName)")
                    continue
                }
                guard event.actor == .agent else {
                    add(line, "hendelsen har actor: \(event.actor.rawValue)")
                    continue
                }
                switch event.action {
                case .create:
                    if !type.create.writers.contains(.agent) {
                        add(line, "agent står ikke i create.writers for typen \(type.name)")
                    }
                case .set:
                    guard let field = event.field, let writers = type.fields[field]?.writers else {
                        add(line, "typen \(type.name) har ikke noe felt `\(event.field ?? "")` som settes med en hendelse")
                        continue
                    }
                    if !writers.contains(.agent) {
                        add(line, "agent står ikke i writers for `\(field)`")
                    }
                }
            }
        }
        return violations
    }

    /// CB3: hver innholdsfil som er en vanlig fil på `head` og ikke på `base` (etter stien, byte for
    /// byte), har en logg på `head` der den første hendelsen er `create` med `value` i
    /// `create.states` for typen til katalogen, etter deklarasjonen på `base`. Id-en tas fra
    /// frontmatter. En ny fil uten gyldig `id` kan ikke knyttes til en logg og avvises. En logg med
    /// brudd på CB1 eller CB2 (i `flagged` ved kallet) vurderes ikke, så den ikke gir to brudd. Filene
    /// med brudd på CB3 legges i `flagged`, med id-en når den er kjent, så loggen ikke vurderes mot CB4.
    static func checkNewFiles(_ declaration: ContentDeclaration, base: ContentTree, head: ContentTree, flagged: inout ContentFlags) -> [GateViolation] {
        var violations: [GateViolation] = []
        let skipping = flagged
        // En oppføring som ikke er en vanlig fil på base (symlenke, katalog, undermodul), er fraværende,
        // som i CB1 og CB2.
        for key in head.files.keys.sorted(by: { $0.lexicographicallyPrecedes($1) }) where base.files[key]?.mode.isFile != true {
            guard let entry = head.files[key], entry.mode.isFile else { continue }
            let path = String(decoding: key, as: UTF8.self)
            func add(_ problem: String) {
                violations.append(GateViolation(
                    rule: .cb3,
                    path: path,
                    message: "\(path): \(problem); en innholdsfil som er ny på grenen, starter med create i en tilstand fra create.states."
                ))
            }
            guard let type = declaration.type(forFileAt: path) else { continue }
            guard let id = ParsedContentFile.check(path: path, bytes: [UInt8](entry.bytes), type: type).id else {
                add("filen har ingen gyldig id, så den kan ikke knyttes til en logg")
                flagged.flag(file: path)
                continue
            }
            let logName = "\(id).jsonl"
            let logPath = "\(declaration.logDir)/\(logName)"
            if skipping.contains(log: logPath) { continue }
            guard let log = head.logs.entries[Data(logName.utf8)], log.mode.isFile else {
                add("filen har ingen logg i \(logPath)")
                flagged.flag(file: path)
                flagged.flag(id: id)
                continue
            }
            let firstLine = log.bytes.split(separator: 0x0A, maxSplits: 1, omittingEmptySubsequences: false).first ?? Data()
            guard case .success(let event) = ParsedContentLog.event(Array(firstLine), line: 1),
                  event.action == .create, case .string(let state) = event.value else {
                add("den første hendelsen i \(logPath) er ikke create")
                flagged.flag(file: path)
                flagged.flag(id: id)
                continue
            }
            if !type.create.states.contains(state) {
                add("loggen starter med create i `\(state)`, som ikke står i create.states (\(type.create.states.joined(separator: ", ")))")
                flagged.flag(file: path)
                flagged.flag(id: id)
            }
        }
        return violations
    }

    /// En ny hendelse i en logg uten brudd på CB1, CB2 eller CB3, med loggens sti og typen etter
    /// id-prefikset. CB4 og CB5 vurderer de samme hendelsene.
    struct NewEvent: Sendable {
        let path: String
        let event: ContentEvent
        let type: ContentType
    }

    /// De nye hendelsene (som i CB2) i loggene som ikke står i `skipping`, sortert etter loggens navn
    /// og linjen.
    static func newEvents(_ declaration: ContentDeclaration, base: LogTree, head: LogTree, skipping: ContentFlags) -> [NewEvent] {
        var events: [NewEvent] = []
        for name in head.entries.keys.sorted(by: { $0.lexicographicallyPrecedes($1) }) {
            guard let new = head.entries[name], new.mode.isFile,
                  let added = addedEvents(base: base.entries[name], head: new) else { continue }
            let fileName = String(decoding: name, as: UTF8.self)
            let path = "\(declaration.logDir)/\(fileName)"
            let id = String(fileName.dropLast(".jsonl".count))
            guard !skipping.contains(log: path),
                  let type = declaration.types.first(where: { id.hasPrefix($0.idPrefix + "-") }) else { continue }
            for (offset, bytes) in added.lines.enumerated() {
                // Loggen består CB2, så hver ny linje er en hendelse for id-en.
                guard case .success(let event) = ParsedContentLog.event(Array(bytes), line: added.firstLine + offset) else { continue }
                events.append(NewEvent(path: path, event: event, type: type))
            }
        }
        return events
    }

    /// CB4: en ny hendelse som setter et felt av slaget `control` etter deklarasjonen på `base`, avvises
    /// når `fate_text` for loggens id er endret fra `base` til `head`. Teksten slås opp etter id i
    /// frontmatter, ikke etter sti, så en flyttet og endret fil gir CB4. Gaten feiler lukket: har ikke
    /// nøyaktig én fil id-en og en lesbar `fate_text` på begge sider, regnes teksten som endret. Det
    /// dekker en fil som er ny på grenen (beslutning 8).
    static func checkControls(_ events: [NewEvent], base: [String: ContentTree.Text], head: [String: ContentTree.Text]) -> [GateViolation] {
        events.compactMap { new in
            let event = new.event
            guard event.action == .set, let field = event.field, new.type.fields[field]?.kind == .control,
                  let problem = textChange(base: base[event.id], head: head[event.id]) else { return nil }
            return GateViolation(
                rule: .cb4,
                path: new.path,
                message: "\(new.path):\(event.line): agenten setter `\(field)` (control) for \(event.id), men \(problem); en tekst agenten har endret, kontrolleres fra en annen gren eller av fate-eier."
            )
        }
    }

    /// CB5: `text_hash` i hver ny hendelse, `create` og `set` av alle slag felt, er avtrykket av
    /// `fate_text` for id-en på `head`, slått opp etter id som i CB4. Gaten feiler lukket: har ikke
    /// nøyaktig én fil id-en og en lesbar `fate_text` på `head`, har ingen hendelse riktig avtrykk.
    /// Én CB5 per hendelse. En logg med brudd på CB4 (i `skipping`) vurderes ikke.
    static func checkHashes(_ events: [NewEvent], head: [String: ContentTree.Text], skipping: ContentFlags) -> [GateViolation] {
        events.compactMap { new in
            let event = new.event
            guard !skipping.contains(log: new.path) else { return nil }
            let problem: String
            switch head[event.id] {
            case .readable(let hash)?:
                guard event.textHash != hash else { return nil }
                problem = "`text_hash` er \(event.textHash), men avtrykket av fate_text på head er \(hash)"
            case .unreadable?:
                problem = "fate_text kan ikke leses på head"
            case .duplicate(let count)?:
                problem = "\(count) innholdsfiler har id-en på head"
            case nil:
                problem = "ingen innholdsfil har id-en på head"
            }
            return GateViolation(
                rule: .cb5,
                path: new.path,
                message: "\(new.path):\(event.line): \(event.id): \(problem); `text_hash` i en ny hendelse er avtrykket av teksten slik den er på head."
            )
        }
    }

    /// Hvorfor `fate_text` for en id regnes som endret fra `base` til `head`, eller `nil` når begge sider
    /// har nøyaktig én fil med id-en og den samme normaliserte teksten.
    static func textChange(base: ContentTree.Text?, head: ContentTree.Text?) -> String? {
        if case .readable(let old)? = base, case .readable(let new)? = head {
            return old == new ? nil : "fate_text er endret fra base til head"
        }
        func problem(_ text: ContentTree.Text?, on side: String) -> String? {
            switch text {
            case nil: "ingen innholdsfil har id-en på \(side)"
            case .unreadable?: "fate_text kan ikke leses på \(side)"
            case .duplicate(let count)?: "\(count) innholdsfiler har id-en på \(side)"
            case .readable?: nil
            }
        }
        return problem(base, on: "base") ?? problem(head, on: "head")
    }

    /// De nye linjene i en logg på `head`, og linjenummeret til den første. En logg uten vanlig fil
    /// på `base` består bare av nye linjer. `nil` når loggen bryter CB1, så den ikke gir CB2 i tillegg.
    static func addedEvents(base: TreeEntry?, head: TreeEntry) -> (firstLine: Int, lines: [Data])? {
        var added = head.bytes
        var firstLine = 1
        if let base, base.mode.isFile {
            guard isEventPrefix(base.bytes, of: head.bytes) else { return nil }
            added = head.bytes.dropFirst(base.bytes.count)
            let endsWithLF = base.bytes.isEmpty || base.bytes.last == 0x0A
            if !endsWithLF, added.first == 0x0A { added = added.dropFirst() }
            firstLine = base.bytes.filter { $0 == 0x0A }.count + (endsWithLF ? 1 : 2)
        }
        var lines = added.split(separator: 0x0A, omittingEmptySubsequences: false).map { Data($0) }
        if lines.last?.isEmpty == true { lines.removeLast() }
        return (firstLine, lines)
    }

    /// Bytene på `base` er et prefiks av bytene på `head`, og slutter på en linjegrense: `base` er tom
    /// eller slutter med LF, eller `head` er lik `base` eller fortsetter med LF. Uten grensen kunne
    /// `head` legge til på den siste linjen i en logg uten LF til slutt og endre den siste hendelsen.
    static func isEventPrefix(_ base: Data, of head: Data) -> Bool {
        guard head.starts(with: base) else { return false }
        if base.isEmpty || base.last == 0x0A || head.count == base.count { return true }
        return head[head.index(head.startIndex, offsetBy: base.count)] == 0x0A
    }

    /// CB0: finnes `fate-content.json` på `base` eller `head`, må den finnes på begge, være byte for
    /// byte lik og være en vanlig fil (`100644` eller `100755`) begge steder (`DeclarationComparison`).
    static func declarationViolation(_ change: DeclarationChange) -> GateViolation {
        let path = ContentChecker.declarationName
        let problem: String
        switch change {
        case .created:
            problem = "agenten kan ikke opprette deklarasjonen av fate-innhold"
        case .deleted:
            problem = "agenten kan ikke slette deklarasjonen av fate-innhold"
        case .notAFile(let base, let head):
            problem = "deklarasjonen må være en vanlig fil (100644 eller 100755) på begge sider, men har modus \(base.rawValue) på base og \(head.rawValue) på head"
        case .modified:
            problem = "agenten kan ikke endre deklarasjonen av fate-innhold"
        }
        return GateViolation(
            rule: .cb0,
            path: path,
            message: "\(path): \(problem); den endres bare av fate-eier på hovedgrenen."
        )
    }

    private static func checkProtectApproved(
        _ change: FileChange,
        basePlan: PlanSnapshot,
        commit: CommitOID?
    ) -> GateViolation? {
        guard GuardEngine.isPlanFile(change.path) else { return nil }
        switch change.kind {
        case .deleted:
            return nil
        case .added(.binary), .modified(.binary):
            return GateViolation(
                rule: .protectApproved,
                path: change.path,
                commit: commit,
                message: "\(change.path): binær plan-fil kan ikke verifiseres – feiler lukket."
            )
        case .added(.text(let content)), .modified(.text(let content)):
            let op = FileOperation.write(content: content, append: false)
            guard let reason = GuardEngine.protectApproved(change.path, op, basePlan.reader) else {
                return nil
            }
            return GateViolation(
                rule: .protectApproved,
                path: change.path,
                commit: commit,
                message: reason
            )
        }
    }

    private static func checkNoMachinePaths(
        _ change: FileChange,
        commit: CommitOID?
    ) -> GateViolation? {
        switch change.kind {
        case .added(.text(let content)), .modified(.text(let content)):
            guard let hit = GuardEngine.firstMachinePath(in: content) else { return nil }
            return GateViolation(
                rule: .noMachinePaths,
                path: change.path,
                commit: commit,
                message: "\(change.path): inneholder maskinsti (\(hit)). Bruk en plassholder i stedet."
            )
        case .added(.binary), .modified(.binary), .deleted:
            return nil
        }
    }

    private static func checkHeadPlan(_ snapshot: PlanSnapshot) -> [GateViolation] {
        do throws(ReadError) {
            let report = try PlanChecker.check(at: "plan", reader: snapshot.reader)
            guard !report.ok else { return [] }
            return report.diagnostics.map { diag in
                GateViolation(rule: .planInvalid, path: diag.file, message: diag.message)
            }
        } catch {
            return [GateViolation(
                rule: .planInvalid,
                path: error.path,
                message: "plan/ ved head kunne ikke kontrolleres (\(error.path): \(error.message)) – feiler lukket."
            )]
        }
    }

    private enum GraphLoad: Sendable {
        case valid(PlanGraph)
        case invalid(String)
    }

    private static func loadGraph(_ snapshot: PlanSnapshot) -> GraphLoad {
        do throws(ReadError) {
            let report = try PlanChecker.check(at: "plan", reader: snapshot.reader)
            if let graph = report.graph {
                return .valid(graph)
            }
            return .invalid("plan/ har \(report.diagnostics.count) regelbrudd")
        } catch {
            return .invalid("\(error.path): \(error.message)")
        }
    }

    private static func checkExecutableIntersection(
        baseGraph: GraphLoad,
        mainGraph: GraphLoad,
        baseOID: CommitOID,
        mainOID: CommitOID
    ) -> GateViolation? {
        let base: PlanGraph
        switch baseGraph {
        case .valid(let g):
            base = g
        case .invalid(let why):
            return GateViolation(
                rule: .executableNode,
                message: "kan ikke verifisere Executable node ved base (\(baseOID.short)): \(why) – feiler lukket."
            )
        }

        let main: PlanGraph
        switch mainGraph {
        case .valid(let g):
            main = g
        case .invalid(let why):
            return GateViolation(
                rule: .executableNode,
                message: "kan ikke verifisere Executable node på hovedgrenen (\(mainOID.short)): \(why) – feiler lukket."
            )
        }

        let baseExec = Set(base.executable)
        if baseExec.isEmpty {
            return GateViolation(
                rule: .executableNode,
                message: "ingen Executable node ved base (\(baseOID.short))."
            )
        }

        let mainExec = Set(main.executable)
        if mainExec.isEmpty {
            return GateViolation(
                rule: .executableNode,
                message: "ingen Executable node på hovedgrenen (\(mainOID.short))."
            )
        }

        if baseExec.intersection(mainExec).isEmpty {
            return GateViolation(
                rule: .executableNode,
                message: "ingen felles Executable node ved base (\(baseOID.short)) og hovedgrenen (\(mainOID.short)); menneske-godkjenning er endret eller tilbakekalt."
            )
        }

        return nil
    }

    // MARK: - Statusoverganger i plan-filer

    /// Statusovergangen i en plan-fil som agenten endrer. Gaten avgjør den fra statusen ved base og etter
    /// endringen; `approved` sjekkes av `protect-approved`. En binær fil, en sletting og frontmatter eller
    /// status etter endringen som ikke kan leses, gir ingen brudd her: de fanges av `protect-approved`,
    /// `plan-deleted` og `plan-invalid`.
    private static func checkPlanTransition(
        _ change: FileChange,
        plans: PlanContext,
        commit: CommitOID?
    ) -> [GateViolation] {
        guard let after = statusAfter(change),
              let finding = transitionFinding(path: change.path, after: after, plans: plans) else {
            return []
        }
        return [GateViolation(
            rule: finding.rule,
            path: change.path,
            commit: commit,
            message: "\(change.path): \(finding.message)"
        )]
    }

    /// Regelen og meldingen, uten stien foran, for en overgang gaten avviser.
    private typealias TransitionFinding = (rule: GateRule, message: String)

    /// Hva gaten gjør med et statusbytte i en plan-fil som finnes ved base. Rekkefølgen i `init` er
    /// tabellen: lik status, så alt til `done`, så alt fra `done`, så `backlog → active`, og resten.
    private enum StatusChange {
        /// Ingen endring i status.
        case unchanged
        /// Til `done`: bare mennesket setter `done` (`protect-done`).
        case toDone
        /// Fra `done`: `done` er en sluttilstand.
        case fromDone
        /// `backlog → active`: den eneste overgangen agenten kan gjøre. Domenet avgjør den med
        /// `PlanNode.applying(.start(_:), by: .agent)` når noden er Executable ved base og på hovedgrenen.
        case start
        /// Alle andre bytter.
        case forbidden

        init(from before: NodeStatus, to after: NodeStatus) {
            switch (before, after) {
            case _ where before == after: self = .unchanged
            case (_, .done): self = .toDone
            case (.done, _): self = .fromDone
            case (.backlog, .active): self = .start
            default: self = .forbidden
            }
        }
    }

    /// Overgangen fra base til `after`, eller `nil` når gaten tillater den.
    private static func transitionFinding(path: String, after: NodeStatus, plans: PlanContext) -> TransitionFinding? {
        guard let beforeText = plans.basePlan.files[path] else { return newPlanFileFinding(after) }
        guard let before = readStatus(beforeText) else {
            return (.illegalAgentTransition, "status ved base kan ikke leses – feiler lukket.")
        }
        switch StatusChange(from: before.status, to: after) {
        case .unchanged:
            return nil
        case .toDone:
            return (.protectDone, "status: done kan bare settes av mennesket på hovedgrenen.")
        case .fromDone:
            return (.illegalAgentTransition, "status done er terminal og kan ikke endres til \(after.rawValue).")
        case .start:
            return startFailure(before.front, plans: plans).map { (.illegalAgentTransition, $0) }
        case .forbidden:
            return (
                .illegalAgentTransition,
                "agenten kan ikke endre status fra \(before.status.rawValue) til \(after.rawValue)."
            )
        }
    }

    /// En ny plan-fil må starte som `backlog`.
    private static func newPlanFileFinding(_ after: NodeStatus) -> TransitionFinding? {
        switch after {
        case .backlog:
            return nil
        case .done:
            return (.protectDone, "ny node på agent-grenen kan ikke ha status: done (bare mennesket setter done).")
        case .active, .paused:
            return (
                .illegalAgentTransition,
                "ny node på agent-grenen må starte med status: backlog (fikk \(after.rawValue))."
            )
        }
    }

    /// Hvorfor `backlog → active` ikke er tillatt, eller `nil` når noden er Executable både ved base og på
    /// hovedgrenen. Feiler lukket når id-en eller en av planene ikke kan leses.
    private static func startFailure(_ front: RawFrontmatter, plans: PlanContext) -> String? {
        guard case .string(let rawID)? = front["id"]?.value, let nodeID = NodeID(rawID) else {
            return "kan ikke avgjøre node-id for backlog → active – feiler lukket."
        }
        return startFailureAtBase(nodeID, plans: plans) ?? startFailureOnMain(nodeID, plans: plans)
    }

    private static func startFailureAtBase(_ nodeID: NodeID, plans: PlanContext) -> String? {
        switch plans.baseGraph {
        case .invalid(let why):
            return "backlog → active krever gyldig plan/ ved base (\(plans.baseOID.short)): \(why)."
        case .valid(let base) where !agentCanStart(nodeID, in: base):
            return "backlog → active krever at \(nodeID) er Executable ved base (\(plans.baseOID.short))."
        case .valid:
            return nil
        }
    }

    private static func startFailureOnMain(_ nodeID: NodeID, plans: PlanContext) -> String? {
        switch plans.mainGraph {
        case .invalid(let why):
            return "backlog → active krever gyldig plan/ på hovedgrenen (\(plans.mainOID.short)): \(why)."
        case .valid(let main) where !main.executable.contains(nodeID):
            return "backlog → active krever at \(nodeID) fortsatt er Executable på hovedgrenen (\(plans.mainOID.short))."
        case .valid:
            return nil
        }
    }

    /// Domenets regel for `backlog → active`: noden er Executable i grafen, og agenten kan starte den.
    private static func agentCanStart(_ id: NodeID, in graph: PlanGraph) -> Bool {
        guard let node = graph.node(id), let witness = graph.executableWitness(for: id) else { return false }
        do {
            _ = try node.applying(.start(witness), by: .agent)
            return true
        } catch {
            return false
        }
    }

    /// Statusen etter endringen, eller `nil` for en binær fil, en sletting, og frontmatter eller status
    /// som ikke kan leses.
    private static func statusAfter(_ change: FileChange) -> NodeStatus? {
        switch change.kind {
        case .added(.text(let text)), .modified(.text(let text)):
            return readStatus(text)?.status
        case .added(.binary), .modified(.binary), .deleted:
            return nil
        }
    }

    /// Frontmatter og status i en plan-fil, eller `nil` når frontmatter ikke kan tolkes eller statusen
    /// mangler eller er ukjent.
    private static func readStatus(_ text: String) -> (front: RawFrontmatter, status: NodeStatus)? {
        let front: RawFrontmatter
        do {
            front = try FrontmatterParser.parse(text)
        } catch {
            return nil
        }
        guard case .string(let raw)? = front["status"]?.value, let status = NodeStatus(rawValue: raw) else {
            return nil
        }
        return (front, status)
    }
}
