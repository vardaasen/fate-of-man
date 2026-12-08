import Foundation

/// Klassifisering av en skallkommando før kjøring (`PreToolUse`).
public enum ShellClassification: Sendable, Hashable {
    /// Alle ledd i kommandoen besto den strenge hvitlisten i `ShellAllowlist`.
    case readOnly
    /// Alt utenfor hvitlisten (potensielt skrivende eller ukjent). Feiler lukket uten Executable node.
    case mutating
}

/// Fail-closed klassifikator mot `ShellAllowlist`, samt en rask forhåndssjekk i `PreToolUse`.
///
/// **Viktig:** Forhåndssjekken på kommandotekst (`heuristicPreCheck`) er en **heuristikk**, ikke
/// hovedvernet (for eksempel vil `cd plan`, variabler eller eksisterende skript gå forbi den).
/// Det deterministiske vernet for `approved` i `plan/*.md` og maskinstier i endrede filer er
/// etterkontrollen i `ShellAudit` (`PostToolUse`).
public enum ShellPolicy {
    public static func classify(_ command: String) -> ShellClassification {
        guard let segments = tokenizeSegments(command), !segments.isEmpty else { return .mutating }
        return segments.allSatisfy(isAllowedSegment) ? .readOnly : .mutating
    }

    /// Rask forhåndssjekk i `PreToolUse` for potensielt skrivende kommandoer (dokumentert som heuristikk).
    /// Fanger åpenbare brudd før kommandoen kjører; `ShellAudit` i `PostToolUse` er hovedvernet.
    public static func heuristicPreCheck(_ command: String) -> (rule: GuardRule, reason: String)? {
        if let hit = GuardEngine.firstMachinePath(in: command) {
            return (.noMachinePaths, "skallkommandoen inneholder maskinsti (\(hit)). Bruk en plassholder i stedet.")
        }
        if touchesControlFlowBypass(command) {
            return (.protectApproved, "heuristikk i PreToolUse: skallkommando som omgår git-gulvet (--no-verify) eller endrer hook-oppsett blokkeres.")
        }
        if touchesPlanDirectory(command) {
            return (.protectApproved, "heuristikk i PreToolUse: bruk filverktøyene for plan/, ikke skallet (etterkontroll i PostToolUse verner også mot indirekte endringer).")
        }
        return nil
    }

    // MARK: - Tokenizer (fail-closed)

    /// Deler kommandostrengen i segmenter skilt av `|`, `&&`, `||` og `;`.
    /// Returnerer `nil` (→ `.mutating`) ved linjeskift, kommandosubstitusjon, prosessubstitusjon,
    /// bakgrunnskjøring (`&`), uavsluttede anførselstegn eller filomdirigering (unntatt `2>/dev/null` og `2>&1`).
    static func tokenizeSegments(_ command: String) -> [[String]]? {
        let chars = Array(command)
        var segments: [[String]] = []
        var currentSegment: [String] = []
        var currentToken = ""
        var hasToken = false
        var inSingle = false
        var inDouble = false
        var i = 0

        func flushToken() {
            if hasToken {
                currentSegment.append(currentToken)
                currentToken = ""
                hasToken = false
            }
        }

        func flushSegment() -> Bool {
            flushToken()
            guard !currentSegment.isEmpty else { return false }
            segments.append(currentSegment)
            currentSegment = []
            return true
        }

        while i < chars.count {
            let c = chars[i]

            // Linjeskift / heredoc / flerlijneskript avvises alltid fra hvitlisten.
            if c == "\n" || c == "\r" || c == "\0" { return nil }

            if inSingle {
                if c == "'" {
                    inSingle = false
                } else {
                    currentToken.append(c)
                }
                i += 1
                continue
            }

            if inDouble {
                if c == "\"" {
                    inDouble = false
                    i += 1
                    continue
                }
                if c == "`" { return nil }
                if c == "$", i + 1 < chars.count, chars[i + 1] == "(" { return nil }
                if c == "\\" {
                    guard i + 1 < chars.count else { return nil }
                    let next = chars[i + 1]
                    if next == "\n" || next == "\r" { return nil }
                    currentToken.append(next)
                    i += 2
                    continue
                }
                currentToken.append(c)
                i += 1
                continue
            }

            // Utenfor anførselstegn.
            switch c {
            case "'":
                inSingle = true
                hasToken = true
                i += 1
            case "\"":
                inDouble = true
                hasToken = true
                i += 1
            case "\\":
                guard i + 1 < chars.count else { return nil }
                let next = chars[i + 1]
                if next == "\n" || next == "\r" { return nil }
                currentToken.append(next)
                hasToken = true
                i += 1
                i += 1
            case " ", "\t":
                flushToken()
                i += 1
            case "`":
                return nil
            case "$":
                if i + 1 < chars.count, chars[i + 1] == "(" { return nil }
                currentToken.append(c)
                hasToken = true
                i += 1
            case ";":
                guard flushSegment() else { return nil }
                i += 1
            case "|":
                guard flushSegment() else { return nil }
                if i + 1 < chars.count, chars[i + 1] == "|" {
                    i += 2
                } else {
                    i += 1
                }
            case "&":
                if i + 1 < chars.count, chars[i + 1] == "&" {
                    guard flushSegment() else { return nil }
                    i += 2
                } else {
                    // Enkelt `&` (bakgrunnsprosess eller `&>`) er aldri i hvitlisten.
                    return nil
                }
            case ">":
                // Bare eksakt `2>/dev/null` og `2>&1` godtas som stderr-omdirigering.
                guard currentToken == "2" else { return nil }
                let rest = String(chars[(i + 1)...])
                if rest.hasPrefix("/dev/null"), isBoundary(chars, index: i + 1 + 9) {
                    currentToken = ""
                    hasToken = false
                    i += 1 + 9
                } else if rest.hasPrefix("&1"), isBoundary(chars, index: i + 1 + 2) {
                    currentToken = ""
                    hasToken = false
                    i += 1 + 2
                } else {
                    return nil
                }
            case "<":
                // Prosessubstitusjon `<(...)`, heredoc `<<` og generell omdirigering avvises.
                return nil
            default:
                currentToken.append(c)
                hasToken = true
                i += 1
            }
        }

        if inSingle || inDouble { return nil }
        guard flushSegment() else { return nil }
        return segments
    }

    private static func isBoundary(_ chars: [Character], index: Int) -> Bool {
        guard index < chars.count else { return true }
        let c = chars[index]
        return c == " " || c == "\t" || c == "|" || c == "&" || c == ";"
    }

    // MARK: - Regelsjekk per segment

    private static func isAllowedSegment(_ tokens: [String]) -> Bool {
        guard let cmd = tokens.first, !cmd.isEmpty else { return false }
        // Innledende miljøvariabel (f.eks. `GIT_EXTERNAL_DIFF=... git diff` eller `PATH=... ls`) avvises.
        if cmd.contains("=") || cmd.contains("/") { return false }
        guard let rule = ShellAllowlist.rules[cmd] else { return false }
        let args = Array(tokens.dropFirst())

        if rule.subcommands != nil || !rule.twoLevelSubcommands.isEmpty {
            return checkWithSubcommand(rule: rule, args: args)
        }
        return checkSimple(rule: rule, args: args)
    }

    private static func checkSimple(rule: ShellAllowlist.CommandRule, args: [String]) -> Bool {
        if hasForbiddenFlag(args, forbidden: rule.forbiddenFlags, forbiddenShort: rule.forbiddenShortFlags, flagsWithArg: rule.flagsWithArg) {
            return false
        }
        if let maxPos = rule.maxPositionalArgs {
            if countPositionals(args, flagsWithArg: rule.flagsWithArg) > maxPos { return false }
        }
        if rule.specialCheck == .sedScript {
            return checkSedArgs(args)
        }
        return true
    }

    private static func checkWithSubcommand(rule: ShellAllowlist.CommandRule, args: [String]) -> Bool {
        var idx = 0
        while idx < args.count {
            let arg = args[idx]
            // Sjekk globale forbudte flagg (inkludert `git -c` og `-cfoo=bar`) før underkommandoen.
            if isForbiddenToken(arg, forbidden: rule.forbiddenFlags, forbiddenShort: rule.forbiddenShortFlags) {
                return false
            }
            if rule.prefixFlagsWithArg.contains(arg) {
                guard idx + 1 < args.count else { return false }
                idx += 2
                continue
            }
            if rule.prefixFlagsNoArg.contains(arg) {
                idx += 1
                continue
            }
            // Ukjent flagg foran underkommando (med unntak for `--version` / `-h` / `--help` hvis de er tillatt som subcommand).
            if arg.hasPrefix("-"), rule.subcommands?.contains(arg) != true {
                return false
            }
            break
        }

        guard idx < args.count else { return false }
        let first = args[idx]
        let rest = Array(args[(idx + 1)...])

        // To-nivå underkommando (for eksempel `gh issue view`, `swift package describe`).
        if let second = rest.first, rule.twoLevelSubcommands.contains("\(first) \(second)") {
            let subArgs = Array(rest.dropFirst())
            if hasForbiddenFlag(subArgs, forbidden: rule.forbiddenFlags, forbiddenShort: rule.forbiddenShortFlags, flagsWithArg: rule.flagsWithArg) {
                return false
            }
            return true
        }

        // Første-nivå underkommando.
        guard let allowedSubs = rule.subcommands, allowedSubs.contains(first) else { return false }
        let combinedForbidden = rule.forbiddenFlags.union(rule.forbiddenFlagsBySubcommand[first] ?? [])
        let combinedShort = rule.forbiddenShortFlags.union(rule.forbiddenShortFlagsBySubcommand[first] ?? [])
        let subFlagsWithArg = rule.flagsWithArg.union(rule.flagsWithArgBySubcommand[first] ?? [])

        if hasForbiddenFlag(rest, forbidden: combinedForbidden, forbiddenShort: combinedShort, flagsWithArg: subFlagsWithArg) {
            return false
        }
        if let required = rule.requiredAnyFlagBySubcommand[first] {
            let hasRequired = rest.contains { arg in
                required.contains(arg) || required.contains { arg.hasPrefix("\($0)=") }
            }
            if !hasRequired { return false }
        }
        if let maxPos = rule.maxPositionalArgsBySubcommand[first] {
            if countPositionals(rest, flagsWithArg: subFlagsWithArg) > maxPos { return false }
        }
        return true
    }

    private static func hasForbiddenFlag(_ args: [String], forbidden: Set<String>, forbiddenShort: Set<Character>, flagsWithArg: Set<String>) -> Bool {
        var i = 0
        while i < args.count {
            let arg = args[i]
            if arg == "--" { break }
            if isForbiddenToken(arg, forbidden: forbidden, forbiddenShort: forbiddenShort) { return true }
            if flagsWithArg.contains(arg) {
                i += 2
                continue
            }
            i += 1
        }
        return false
    }

    private static func isForbiddenToken(_ arg: String, forbidden: Set<String>, forbiddenShort: Set<Character>) -> Bool {
        if forbidden.contains(arg) { return true }
        for f in forbidden where f.hasPrefix("--") && arg.hasPrefix("\(f)=") {
            return true
        }
        // Korte flagg: `-i`, `-i.bak`, `-ni`, `-cfoo=bar`, `-bC`, `-oout`.
        if arg.hasPrefix("-"), !arg.hasPrefix("--"), arg.count >= 2 {
            let body = arg.dropFirst()
            // Hvis første tegn er forbudt kortflagg (fanger også `-cfoo=bar`, `-i.bak`, `-oout`).
            if let first = body.first, forbiddenShort.contains(first) { return true }
            // Sammenslåtte korte flagg (bare bokstaver/tall, ingen `=`): sjekk alle tegn.
            if !body.contains("=") {
                for ch in body where forbiddenShort.contains(ch) { return true }
            }
        }
        return false
    }

    private static func countPositionals(_ args: [String], flagsWithArg: Set<String>) -> Int {
        var count = 0
        var afterDoubleDash = false
        var i = 0
        while i < args.count {
            let arg = args[i]
            if afterDoubleDash {
                count += 1
                i += 1
                continue
            }
            if arg == "--" {
                afterDoubleDash = true
                i += 1
                continue
            }
            // Enkelt `-` er en posisjonell operand (stdin), ikke et flagg.
            if arg == "-" || !arg.hasPrefix("-") {
                count += 1
                i += 1
                continue
            }
            if flagsWithArg.contains(arg) {
                i += 2
                continue
            }
            i += 1
        }
        return count
    }

    // MARK: - `sed`-skriptvalidering (sperrer `e`, `w`, `W`)

    static func checkSedArgs(_ args: [String]) -> Bool {
        var scripts: [String] = []
        var sawExplicitExpr = false
        var afterDoubleDash = false
        var positionals: [String] = []
        var i = 0

        while i < args.count {
            let arg = args[i]
            if !afterDoubleDash {
                if arg == "--" {
                    afterDoubleDash = true
                    i += 1
                    continue
                }
                if arg == "-e" || arg == "--expression" {
                    guard i + 1 < args.count else { return false }
                    scripts.append(args[i + 1])
                    sawExplicitExpr = true
                    i += 2
                    continue
                }
                if arg.hasPrefix("--expression=") {
                    scripts.append(String(arg.dropFirst("--expression=".count)))
                    sawExplicitExpr = true
                    i += 1
                    continue
                }
                if arg.hasPrefix("-e"), arg.count > 2 {
                    scripts.append(String(arg.dropFirst(2)))
                    sawExplicitExpr = true
                    i += 1
                    continue
                }
                if arg.hasPrefix("-"), arg != "-" {
                    // Bare kjente lesende sed-flagg godtas (fail-closed).
                    let allowedLong: Set<String> = ["--quiet", "--silent", "--regexp-extended", "--unbuffered", "--null-data", "--posix"]
                    if arg.hasPrefix("--") {
                        guard allowedLong.contains(arg) else { return false }
                    } else {
                        let allowedShort: Set<Character> = ["n", "E", "r", "u", "z", "l"]
                        guard arg.dropFirst().allSatisfy({ allowedShort.contains($0) }) else { return false }
                    }
                    i += 1
                    continue
                }
            }
            positionals.append(arg)
            i += 1
        }

        if !sawExplicitExpr {
            guard let first = positionals.first else { return false }
            scripts.append(first)
        }
        guard !scripts.isEmpty else { return false }
        return scripts.allSatisfy(isSafeSedScript)
    }

    /// Parser `sed`-uttrykket strengt og avviser kommandoene `e`, `w`, `W` (også som `s`-flagg)
    /// samt alt som ikke gjenkjennes (fail-closed).
    static func isSafeSedScript(_ script: String) -> Bool {
        let chars = Array(script)
        var i = 0

        func skipSpaces() {
            while i < chars.count, chars[i] == " " || chars[i] == "\t" { i += 1 }
        }

        func skipDelimited(delimiter: Character) -> Bool {
            while i < chars.count {
                if chars[i] == "\\" {
                    i += 2
                    continue
                }
                if chars[i] == delimiter {
                    i += 1
                    return true
                }
                i += 1
            }
            return false
        }

        func skipAddress() -> Bool {
            skipSpaces()
            guard i < chars.count else { return true }
            if chars[i] == "$" {
                i += 1
                return true
            }
            if chars[i].isNumber {
                while i < chars.count, chars[i].isNumber { i += 1 }
                if i < chars.count, chars[i] == "~" {
                    i += 1
                    while i < chars.count, chars[i].isNumber { i += 1 }
                }
                return true
            }
            if chars[i] == "/" {
                i += 1
                return skipDelimited(delimiter: "/")
            }
            if chars[i] == "\\", i + 1 < chars.count {
                let d = chars[i + 1]
                i += 2
                return skipDelimited(delimiter: d)
            }
            return true
        }

        while i < chars.count {
            skipSpaces()
            if i >= chars.count { break }
            if chars[i] == ";" || chars[i] == "}" || chars[i] == "{" {
                i += 1
                continue
            }
            if chars[i] == "#" {
                // Kommentar til slutten av linjen/uttrykket.
                break
            }

            // Valgfri første adresse og eventuell `,adresse2` eller `,+N`.
            guard skipAddress() else { return false }
            skipSpaces()
            if i < chars.count, chars[i] == "," {
                i += 1
                skipSpaces()
                if i < chars.count, chars[i] == "+" { i += 1 }
                guard skipAddress() else { return false }
                skipSpaces()
            }
            while i < chars.count, chars[i] == "!" {
                i += 1
                skipSpaces()
            }
            if i >= chars.count { break }

            let cmd = chars[i]
            if cmd == "{" {
                i += 1
                continue
            }
            i += 1

            switch cmd {
            case "e", "w", "W":
                // `e` kjører skallkommando; `w`/`W` skriver fil.
                return false
            case "s":
                guard i < chars.count else { return false }
                let delim = chars[i]
                i += 1
                guard skipDelimited(delimiter: delim), skipDelimited(delimiter: delim) else { return false }
                // Flagg etter `s/pat/rep/`: tillat bare `g`, `p`, `i`, `I`, `m`, `M` og sifre (N-te treff).
                // `e`, `w`, `W` og alt ukjent avvises!
                while i < chars.count, chars[i] != ";" && chars[i] != "}" && chars[i] != " " && chars[i] != "\t" {
                    let flag = chars[i]
                    guard flag == "g" || flag == "p" || flag == "i" || flag == "I" || flag == "m" || flag == "M" || flag.isNumber else {
                        return false
                    }
                    i += 1
                }
            case "y":
                guard i < chars.count else { return false }
                let delim = chars[i]
                i += 1
                guard skipDelimited(delimiter: delim), skipDelimited(delimiter: delim) else { return false }
            case "p", "P", "d", "D", "q", "Q", "n", "N", "h", "H", "g", "G", "x", "l", "=", "z":
                // Rene redigerings-/utskriftskommandoer uten skrive- eller kjøre-sideeffekt.
                if cmd == "q" || cmd == "Q" {
                    skipSpaces()
                    while i < chars.count, chars[i].isNumber { i += 1 }
                }
            case ":", "b", "t", "T":
                skipSpaces()
                while i < chars.count, chars[i] != ";" && chars[i] != "}" && chars[i] != " " && chars[i] != "\t" {
                    i += 1
                }
            default:
                // Alt ukjent avvises (fail-closed).
                return false
            }
        }
        return true
    }

    // MARK: - Heuristikk i PreToolUse (rask forhåndssjekk, ikke hovedvernet)

    private static func touchesControlFlowBypass(_ command: String) -> Bool {
        // `git commit --no-verify` eller `git commit -n`
        if command.contains("--no-verify") { return true }
        if let range = command.range(of: "git\\s+commit\\b[^;|&\\n]*\\s-[a-zA-Z]*n", options: .regularExpression),
           !range.isEmpty {
            return true
        }
        let protectedFragments = [
            "core.hooksPath",
            ".git/config",
            ".githooks",
            ".claude/settings",
            ".agents/hooks",
            ".github/hooks",
        ]
        return protectedFragments.contains { command.localizedCaseInsensitiveContains($0) }
    }

    private static func touchesPlanDirectory(_ command: String) -> Bool {
        command.range(of: "(?:^|[\\s\"'=:/(])plan(?:/|$|[\\s\"';)&|])", options: .regularExpression) != nil
    }
}
