# Errors and blockers
- Direct GitHub Git transport unavailable on the current host (DNS failure). No installed/authenticated agent CLI. No Gradle/Android SDK, no macOS Xcode. Real native execution requires a suitable host.
- Controller defect: reported token exhaustion was initially classified as unknown usage/blocked. Fixed ordering so known budget exhaustion takes precedence; retest passed.
- Test-fixture defect: a supposed no-progress fixture incremented a project counter, making the worktree change. Removed that modification for the no-progress case; bounded no-progress regression test passed.
- A multi-test command timed out while the idle watchdog test was running. The individual watchdog test and final batch passed.

## Hardening findings and recovery
- Reproduced a supervisor-crash gap: the original parent could release its lease and relaunch after the watchdog itself was killed, even if a child survived. Added parent-side process-group cleanup, live-member checks, and durable PID recovery; kill-and-resume tests passed.
- The initial Linux test tried `/proc/<pid>/task/<pid>/children`, unavailable in this container. Changed the disposable fixture to report its actual supervisor PID; regression test then passed.
- Unsupported agent-reported blockers previously could remove actionable work. They are now advisory; required verification and bounded retry rules decide actual blocking.
- CLI-level authorization errors now stop instead of wasting retries; ordinary project command authorization errors do not stop the agent. No raw provider error body or credential value is written to diagnostics.
- Several combined test invocations hit the host command timeout. Tests were rerun individually/in parallel in bounded batches and their exit codes captured. Real-agent smoke still stops before any API call because Codex is absent; direct Git transport still fails DNS resolution.

- 2026-12-02: GitHub main showed no commit from the 13:00 or 14:00 Asia/Dhaka scheduled runs; retrieving automation run details returned HTTP 404. Current container has no coding CLI or local authorized API and direct GitHub clone DNS resolution fails. Host start returned exit 2 (checkout missing); real smoke returned exit 2 (Codex executable missing). No autonomous project session launched.
