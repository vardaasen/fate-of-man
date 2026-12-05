import Darwin

/// Kjører editoren i forgrunnen på samme terminal og venter til den avslutter.
enum Editor {
    /// Exit-koden, eller `nil` når prosessen ikke kunne startes.
    ///
    /// TUI-en ignorerer SIGINT, SIGTERM, SIGHUP og SIGWINCH (de leveres som `DispatchSource`),
    /// og ignorerte signaler arves gjennom `exec`. Derfor settes de tilbake til standard for
    /// barnet (`POSIX_SPAWN_SETSIGDEF`), så Ctrl-C og størrelsesendring virker i editoren.
    static func run(_ arguments: [String]) -> Int32? {
        var attr: posix_spawnattr_t?
        posix_spawnattr_init(&attr)
        defer { posix_spawnattr_destroy(&attr) }

        var defaults = sigset_t()
        sigemptyset(&defaults)
        for sig in [SIGINT, SIGTERM, SIGHUP, SIGWINCH, SIGQUIT, SIGPIPE] { sigaddset(&defaults, sig) }
        posix_spawnattr_setsigdefault(&attr, &defaults)
        var mask = sigset_t()
        sigemptyset(&mask)
        posix_spawnattr_setsigmask(&attr, &mask)
        posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_SETSIGMASK))

        let argv: [UnsafeMutablePointer<CChar>?] = arguments.map { strdup($0) } + [nil]
        defer { argv.forEach { free($0) } }

        var pid: pid_t = 0
        guard posix_spawn(&pid, arguments[0], nil, &attr, argv, environ) == 0 else { return nil }
        var status: Int32 = 0
        while waitpid(pid, &status, 0) < 0 {
            guard errno == EINTR else { return nil }
        }
        // WIFEXITED/WEXITSTATUS er makroer som Swift ikke importerer.
        let signaled = status & 0x7F
        return signaled == 0 ? (status >> 8) & 0xFF : 128 + signaled
    }
}
