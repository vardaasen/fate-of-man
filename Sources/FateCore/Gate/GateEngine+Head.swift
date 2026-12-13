import Foundation

extension GateEngine {
    /// Kontrollen av et øyeblikksbilde (CL1–CP, `ContentChecker.check`) på `head`, lest fra git-treet
    /// gjennom `ContentTreeReader`. Et brudd for en id, en logg eller en innholdsfil med brudd på CB
    /// (`flagged`) holdes utenfor, så den ikke gir to brudd. Brudd som ikke hører til en id eller en fil
    /// med brudd på CB (for eksempel CL1 for en symlenket katalog, CD og CG), meldes. Kan treet ikke
    /// leses slik kontrollen trenger, feiler gaten lukket.
    static func checkHead(_ head: ContentTree, flagged: ContentFlags) -> [GateViolation] {
        let reader = ContentTreeReader(tree: head, logDir: flagged.logDir)
        // Et navn som ikke er gyldig UTF-8, hører ikke til en id og meldes alltid.
        let names = reader.invalidNames.map { path in
            GateViolation(rule: .content(.cl1), path: path, message: "\(path): navnet er ikke gyldig UTF-8, så filen kan ikke kontrolleres.")
        }
        let report: ContentReport
        do throws(ReadError) {
            report = try ContentChecker.check(root: ".", reader: reader)
        } catch {
            return [GateViolation(
                rule: .content(.cl1),
                path: error.path,
                message: "\(error.path): fate-innholdet på head kunne ikke leses fra git-treet (\(error.message)) – feiler lukket."
            )]
        }
        return names + report.diagnostics.filter { !flagged.covers($0) }.map { diagnostic in
            let at = [diagnostic.file, diagnostic.line.map(String.init)].compactMap { $0 }.joined(separator: ":")
            return GateViolation(
                rule: .content(diagnostic.rule),
                path: diagnostic.file,
                message: at.isEmpty ? diagnostic.message : "\(at): \(diagnostic.message)"
            )
        }
    }
}
