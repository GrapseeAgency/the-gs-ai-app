# Errors and blockers
- Direct GitHub Git transport unavailable on the current host (DNS failure). No installed/authenticated agent CLI. No Gradle/Android SDK, no macOS Xcode. Real native execution requires a suitable host.
- Controller defect: reported token exhaustion was initially classified as unknown usage/blocked. Fixed ordering so known budget exhaustion takes precedence; retest passed.
- Test-fixture defect: a supposed no-progress fixture incremented a project counter, making the worktree change. Removed that modification for the no-progress case; bounded no-progress regression test passed.
- A multi-test command timed out while the idle watchdog test was running. The individual watchdog test and final batch passed.
