import Foundation

/// Miljøet for prosesser testene starter: arvet miljø uten `GIT_*`, pluss `extra`.
/// Kjøres `swift test` fra en git-hook eller med `GIT_DIR` satt, skal git i testene likevel bare se
/// sine egne midlertidige repoer. Tester som vil prøve et bestemt `GIT_*`-oppsett, sender det i `extra`.
func isolatedTestEnvironment(_ extra: [String: String] = [:]) -> [String: String] {
    var env = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("GIT_") }
    for (key, value) in extra {
        env[key] = value
    }
    return env
}
