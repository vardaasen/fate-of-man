import Foundation

/// Kontrollen av et øyeblikksbilde (CL1–CP, `ContentChecker.check`) på `head`, lest fra git-treet
/// gjennom `ContentTreeReader` før gaten vurderer grenen.
public struct HeadCheck: Sendable, Hashable {
    /// Innholdsfilene og loggene med et navn som ikke er gyldig UTF-8, med hele stien (`\xff` for en
    /// ugyldig byte). Kontrollen kan ikke lese dem, så de er brudd på CL1.
    public let invalidNames: [String]
    /// Bruddene i kontrollen, før de med brudd på CB holdes utenfor.
    public let diagnostics: [ContentDiagnostic]

    public init(invalidNames: [String], diagnostics: [ContentDiagnostic]) {
        self.invalidNames = invalidNames
        self.diagnostics = diagnostics
    }

    /// Kjører kontrollen på `head`. Kaster når treet ikke kan leses slik kontrollen trenger, av andre
    /// grunner enn navnet. Da er det verktøyet som svikter, ikke grenen, og CLI-en gir exit 2.
    public static func read(_ head: ContentTree, logDir: String) throws(ReadError) -> HeadCheck {
        let reader = ContentTreeReader(tree: head, logDir: logDir)
        let report = try ContentChecker.check(root: ".", reader: reader)
        return HeadCheck(invalidNames: reader.invalidNames, diagnostics: report.diagnostics)
    }
}

extension GateEngine {
    /// Bruddene fra kontrollen av `head`. Et brudd for en id, en logg eller en innholdsfil med brudd på
    /// CB (`flagged`) holdes utenfor, så den ikke gir to brudd. Brudd som ikke hører til en id eller en
    /// fil med brudd på CB (for eksempel CL1 for en symlenket katalog eller et ugyldig navn, CD og CG),
    /// meldes.
    static func checkHead(_ check: HeadCheck, flagged: ContentFlags) -> [GateViolation] {
        let names = check.invalidNames.map { path in
            GateViolation(rule: .content(.cl1), path: path, message: "\(path): navnet er ikke gyldig UTF-8, så filen kan ikke kontrolleres.")
        }
        return names + check.diagnostics.filter { !flagged.covers($0) }.map { diagnostic in
            let at = [diagnostic.file, diagnostic.line.map(String.init)].compactMap { $0 }.joined(separator: ":")
            return GateViolation(
                rule: .content(diagnostic.rule),
                path: diagnostic.file,
                message: at.isEmpty ? diagnostic.message : "\(at): \(diagnostic.message)"
            )
        }
    }
}
