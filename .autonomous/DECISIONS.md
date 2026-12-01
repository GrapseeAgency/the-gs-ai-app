# Decisions
- Standard-library Python controller; POSIX flock and independent process-group watchdog. One writer; no automatic push. Controller state and trusted checks live outside the writable project.
- Atomic STATE.json is authoritative; TASKS.json and CHECKPOINT.md are readable derived mirrors. Fixed wall-clock deadline includes downtime, preventing budget reset across interruptions.
- Agent CLI uses Codex exec JSON, workspace-write sandbox and inherited existing authentication. No installation, credentials or permission escalation on this host.
- Verification commands and visual-review evidence are operator-controlled, not accepted from the agent's completion assertion. Native review is bound to the source fingerprint.
- Raw process output is not persisted by default; exit codes, error fingerprints, usage metadata and output digest are recorded. Agent-reported notes must be free of secrets; known token patterns are scrubbed, but scrubbing is not a guarantee.
- CPU/RSS monitoring is process-group best effort, not a hard container quota. Token/cost accounting from completed-turn JSON is optional and not a hard request-level billing cap. Strict provider expenditure caps require provider-enforced limits. No budget is silently inferred from account plan.

- Native audit evidence is a separate project-specific schema check; it does not certify visual quality. This keeps an actionable task available even when pre-existing build tests already pass. The independent source-bound review gate remains required.
