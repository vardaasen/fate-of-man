// Ren datadefinisjon for hvitlisten over lesende og ufarlige skallkommandoer (FOM-12).
// All hvitliste-data bor her på ett sted; evalueringslogikken ligger i `ShellPolicy.swift`.
//
// Merk:
// - `swift test` er bevisst IKKE med (den kjører vilkårlig kode). `swift build` er med.
// - `awk` er bevisst IKKE med (kan skrive filer internt).
// - Flagg/former som kan skrive filer eller kjøre vilkårlige programmer er sperret eksplisitt:
//   `rg --pre/--pre-glob`, `git diff/log/show --output`, `git -c`, `sort --compress-program`,
//   `uniq` med utfil-operand, `sed`-kommandoen `e` (og `w`/`W`, `-i`, `-f`), og `file -C`.

public enum ShellAllowlist {
    public enum SpecialCheck: Sendable, Hashable {
        case sedScript
    }

    public struct CommandRule: Sendable, Hashable {
        public let name: String
        /// Tillatte første-nivå underkommandoer. `nil` betyr ingen krav til underkommando.
        public let subcommands: Set<String>?
        /// Tillatte to-nivå underkommandoer (for eksempel `"issue view"` for `gh`).
        public let twoLevelSubcommands: Set<String>
        /// Flagg tillatt foran underkommandoen som tar ett argument (for eksempel `git -C <dir>`).
        public let prefixFlagsWithArg: Set<String>
        /// Flagg tillatt foran underkommandoen uten argument (for eksempel `git --no-pager`).
        public let prefixFlagsNoArg: Set<String>
        /// Flagg som alltid er forbudt (eksakt match eller `--flagg=…`).
        public let forbiddenFlags: Set<String>
        /// Enkeltbokstav-flagg som alltid er forbudt, også i sammenslåtte flagg (for eksempel `-ni`, `-bC`).
        public let forbiddenShortFlags: Set<Character>
        /// Flagg som tar ett separat argument (brukes til å telle posisjonelle argumenter nøyaktig).
        public let flagsWithArg: Set<String>
        /// Maks antall posisjonelle argumenter for kommandoen, eller `nil` for ubegrenset.
        public let maxPositionalArgs: Int?
        /// Flagg forbudt for bestemte underkommandoer.
        public let forbiddenFlagsBySubcommand: [String: Set<String>]
        /// Enkeltbokstav-flagg forbudt for bestemte underkommandoer.
        public let forbiddenShortFlagsBySubcommand: [String: Set<Character>]
        /// Underkommandoer som krever minst ett av de oppgitte flaggene (for eksempel `git config --get|--list`).
        public let requiredAnyFlagBySubcommand: [String: Set<String>]
        /// Flagg med separat argument for bestemte underkommandoer (til posisjonell telling).
        public let flagsWithArgBySubcommand: [String: Set<String>]
        /// Maks posisjonelle argumenter for bestemte underkommandoer.
        public let maxPositionalArgsBySubcommand: [String: Int]
        /// Spesialsjekk som ikke kan uttrykkes som flagg alene.
        public let specialCheck: SpecialCheck?

        public init(
            name: String,
            subcommands: Set<String>? = nil,
            twoLevelSubcommands: Set<String> = [],
            prefixFlagsWithArg: Set<String> = [],
            prefixFlagsNoArg: Set<String> = [],
            forbiddenFlags: Set<String> = [],
            forbiddenShortFlags: Set<Character> = [],
            flagsWithArg: Set<String> = [],
            maxPositionalArgs: Int? = nil,
            forbiddenFlagsBySubcommand: [String: Set<String>] = [:],
            forbiddenShortFlagsBySubcommand: [String: Set<Character>] = [:],
            requiredAnyFlagBySubcommand: [String: Set<String>] = [:],
            flagsWithArgBySubcommand: [String: Set<String>] = [:],
            maxPositionalArgsBySubcommand: [String: Int] = [:],
            specialCheck: SpecialCheck? = nil
        ) {
            self.name = name
            self.subcommands = subcommands
            self.twoLevelSubcommands = twoLevelSubcommands
            self.prefixFlagsWithArg = prefixFlagsWithArg
            self.prefixFlagsNoArg = prefixFlagsNoArg
            self.forbiddenFlags = forbiddenFlags
            self.forbiddenShortFlags = forbiddenShortFlags
            self.flagsWithArg = flagsWithArg
            self.maxPositionalArgs = maxPositionalArgs
            self.forbiddenFlagsBySubcommand = forbiddenFlagsBySubcommand
            self.forbiddenShortFlagsBySubcommand = forbiddenShortFlagsBySubcommand
            self.requiredAnyFlagBySubcommand = requiredAnyFlagBySubcommand
            self.flagsWithArgBySubcommand = flagsWithArgBySubcommand
            self.maxPositionalArgsBySubcommand = maxPositionalArgsBySubcommand
            self.specialCheck = specialCheck
        }
    }

    /// Rene lesekommandoer uten kjente skriveflagg (omdirigering er allerede sperret globalt).
    public static let simpleReadOnlyNames: [String] = [
        "ls", "pwd", "stat", "wc", "du", "df",
        "realpath", "readlink", "dirname", "basename",
        "which", "type", "printenv", "uname", "date", "true", "false",
        "echo", "printf",
        "cat", "head", "tail", "nl", "cut", "tr", "rev", "comm", "diff", "cmp",
        "shasum", "md5", "cksum", "strings", "hexdump", "od",
        "grep", "egrep", "fgrep", "jq",
    ]

    /// Hele hvitlisten som oppslagstabell etter kommandonavn.
    public static let rules: [String: CommandRule] = {
        var table: [String: CommandRule] = [:]
        for name in simpleReadOnlyNames {
            table[name] = CommandRule(name: name)
        }

        let special: [CommandRule] = [
            // `file -C` / `--compile` skriver en `.mgc`-fil.
            CommandRule(
                name: "file",
                forbiddenFlags: ["-C", "--compile"],
                forbiddenShortFlags: ["C"]
            ),

            // `rg --pre` / `--pre-glob` kjører en ekstern prosess per fil.
            CommandRule(
                name: "rg",
                forbiddenFlags: ["--pre", "--pre-glob"]
            ),

            // `sort -o` / `--output` skriver fil; `--compress-program` kjører et eksternt program.
            CommandRule(
                name: "sort",
                forbiddenFlags: ["-o", "--output", "--compress-program"],
                forbiddenShortFlags: ["o"]
            ),

            // `uniq` med to fil-operander (`uniq in out`) skriver til utfilen. Maks 1 posisjonell operand.
            CommandRule(
                name: "uniq",
                flagsWithArg: ["-f", "-s", "-w", "--skip-fields", "--skip-chars", "--check-chars"],
                maxPositionalArgs: 1
            ),

            // `sed` uten `-i`, `-f` og uten skript-kommandoene `e`, `w`, `W`.
            CommandRule(
                name: "sed",
                forbiddenFlags: ["-i", "--in-place", "-f", "--file"],
                forbiddenShortFlags: ["i", "f"],
                flagsWithArg: ["-e", "--expression"],
                specialCheck: .sedScript
            ),

            // `find` uten handlinger som kjører kommandoer eller skriver/sletter filer.
            CommandRule(
                name: "find",
                forbiddenFlags: [
                    "-exec", "-execdir", "-ok", "-okdir", "-delete",
                    "-fls", "-fprint", "-fprint0", "-fprintf",
                ]
            ),

            // `git`: bare lesende underkommandoer; `-c`, `--config-env`, `--exec-path`, `--ext-diff` og `--output` er sperret.
            CommandRule(
                name: "git",
                subcommands: [
                    "status", "diff", "log", "show", "rev-parse", "ls-files", "ls-tree",
                    "cat-file", "blame", "shortlog", "describe", "merge-base", "check-ignore",
                    "remote", "branch", "tag", "config",
                ],
                prefixFlagsWithArg: ["-C"],
                prefixFlagsNoArg: ["--no-pager", "--paginate", "-P", "--no-optional-locks"],
                forbiddenFlags: [
                    "-c", "--config-env", "--exec-path", "--git-dir", "--work-tree",
                    "--ext-diff", "--output",
                ],
                forbiddenShortFlags: ["c"],
                forbiddenFlagsBySubcommand: [
                    "diff": ["--output", "--ext-diff"],
                    "log": ["--output", "--ext-diff"],
                    "show": ["--output", "--ext-diff"],
                    "branch": [
                        "-d", "-D", "-m", "-M", "-c", "-C", "-f",
                        "--delete", "--move", "--copy", "--force",
                        "--set-upstream-to", "--unset-upstream", "--edit-description",
                        "--create-reflog", "--track",
                    ],
                    "tag": [
                        "-a", "-s", "-u", "-d", "-f", "-m", "-F",
                        "--annotate", "--sign", "--delete", "--force",
                        "--message", "--file", "--local-user",
                    ],
                    "config": [
                        "--global", "--system", "--unset", "--unset-all",
                        "--add", "--replace-all", "--remove-section", "--rename-section",
                        "-e", "--edit", "-f", "--file",
                    ],
                ],
                forbiddenShortFlagsBySubcommand: [
                    "branch": ["d", "D", "m", "M", "c", "C", "f"],
                    "tag": ["a", "s", "u", "d", "f", "m", "F"],
                    "config": ["e", "f"],
                ],
                requiredAnyFlagBySubcommand: [
                    "config": ["--get", "--get-all", "--list", "-l"],
                ],
                flagsWithArgBySubcommand: [
                    "branch": ["--contains", "--no-contains", "--merged", "--no-merged", "--points-at", "--sort", "--format", "--color", "--column"],
                    "tag": ["--contains", "--no-contains", "--merged", "--no-merged", "--points-at", "--sort", "--format", "--color", "--column"],
                ],
                maxPositionalArgsBySubcommand: [
                    "branch": 0,
                    "tag": 0,
                    "remote": 0,
                ]
            ),

            // `fate`: bare skrivebeskyttede underkommandoer.
            CommandRule(
                name: "fate",
                subcommands: ["check", "front", "hasse", "scan", "detect", "help", "--help", "-h"]
            ),

            // `gh`: bare skrivebeskyttede to-nivå underkommandoer.
            CommandRule(
                name: "gh",
                twoLevelSubcommands: [
                    "issue view", "issue list", "issue status",
                    "pr view", "pr list", "pr diff", "pr checks", "pr status",
                    "repo view", "run list", "run view",
                ]
            ),

            // `swift`: bare `build`, `--version` og lesende `package`-kommandoer (aldri `swift test` eller `swift run`).
            CommandRule(
                name: "swift",
                subcommands: ["build", "--version"],
                twoLevelSubcommands: [
                    "package describe", "package dump-package", "package show-dependencies",
                ]
            ),
        ]

        for rule in special {
            table[rule.name] = rule
        }
        return table
    }()
}
