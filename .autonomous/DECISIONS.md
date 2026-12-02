# Decisions
- Standard-library Python controller; POSIX flock and independent process-group watchdog. One writer; no automatic push. Controller state and trusted checks live outside the writable project.
- Atomic STATE.json is authoritative; TASKS.json and CHECKPOINT.md are readable derived mirrors. Fixed wall-clock deadline includes downtime, preventing budget reset across interruptions.
- Agent CLI uses Codex exec JSON, workspace-write sandbox and inherited existing authentication. No installation, credentials or permission escalation on this host.
- Verification commands and visual-review evidence are operator-controlled, not accepted from the agent's completion assertion. Native review is bound to the source fingerprint.
- Raw process output is not persisted by default; exit codes, error fingerprints, usage metadata and output digest are recorded. Agent-reported notes must be free of secrets; known token patterns are scrubbed, but scrubbing is not a guarantee.
- CPU/RSS monitoring is process-group best effort, not a hard container quota. Token/cost accounting from completed-turn JSON is optional and not a hard request-level billing cap. Strict provider expenditure caps require provider-enforced limits. No budget is silently inferred from account plan.

- Native audit evidence is a separate project-specific schema check; it does not certify visual quality. This keeps an actionable task available even when pre-existing build tests already pass. The independent source-bound review gate remains required.

## Controller hardening
- Require an operator-configured CLI authentication probe before launching an agent. Authentication failures from agent events or CLI stderr block further retries; project command errors are not treated as provider authorization failures.
- Retain bounded diagnostic categories, safe repository-relative compiler locations and fingerprints instead of raw command output. Rate-limit signals cause bounded longer backoff. Silent CPU-active processes are not stopped solely because they have no output; hard session/deadline limits remain.
- Persist the active supervisor PID. If a supervisor is killed, the controller kills its own just-launched process group and confirms no live members remain before relaunch. Resume observes the recorded group rather than killing a stale potentially reused PID. Dedicated OS/cgroup isolation is still required to contain deliberately detached processes.
- Reject newly changed symlinks and outside-worktree resolution. Stop subsequent verification gates immediately if source changes during verification. An unsupported agent-reported blocker is advisory, not an authority to discard mandatory work.
- Audit evidence includes actual platform-relative file paths and SHA-256 digests; missing, stale and cross-platform evidence fails independently. This proves source binding and coverage, not visual correctness.
- The live smoke test now requires two distinct successful agent subprocesses and independent phase gates. It cannot report success after a single session.

- 2026-12-02: Added an operator-owned host launcher for existing ChatGPT-authenticated Codex CLI. It refuses API-key mode and missing live smoke receipts; detached supervision uses an inherited exclusive lease and bounded restart after abnormal controller death. It does not install a service, reset budget or automatically publish unreviewed changes.
