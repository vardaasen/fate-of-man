import Foundation

/// Miljøet for prosesser testene starter: arvet miljø uten `GIT_*` og `FATE_*`, pluss `extra`.
/// Kjøres `swift test` fra en git-hook eller med `GIT_DIR` satt, skal git i testene likevel bare se
/// sine egne midlertidige repoer, og en `FATE_POOL` eller `FATE_BIN` i utviklerens skall skal ikke
/// endre utdata fra `fate`. Tester som vil prøve et bestemt oppsett, sender det i `extra`.
func isolatedTestEnvironment(_ extra: [String: String] = [:]) -> [String: String] {
    var env = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("GIT_") && !$0.key.hasPrefix("FATE_") }
    for (key, value) in extra {
        env[key] = value
    }
    return env
}
