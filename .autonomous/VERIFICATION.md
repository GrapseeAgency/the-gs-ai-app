# Verification evidence
Controller integration tests will be appended after execution. No native app builds or real AI sessions have been run on this host.

## Executed controller tests — 18/18 passed
Each integration test used actual subprocesses, a temporary Git worktree, and an explicitly non-AI Python fixture. Tests were executed in three batches against the final controller source after fixes. The following are the observed successful test methods:

- `test_continuation_reject_done_and_discover`: false done rejected; second fresh process launched; discovered task persisted; final verification passed; resume did not relaunch completed work.
- `test_failure_recovers`: nonzero exit 9 after simulated context exhaustion; fresh session recovered and passed.
- `test_manual_stop_and_resume`: stop terminated active process; resume preserved progress and completed.
- `test_controller_killed_recovery_and_lock`: duplicate launch rejected; SIGKILL of controller; independent worker cleanup and checkpoint recovery; next session verified.
- `test_time_budget`: shortened wall-clock budget stopped process and remained exhausted on resume.
- `test_scope_violation_preserves_work`: outside-scope file detected; no destructive rollback.
- `test_token_budget`: reported token ceiling reached; budget exhausted.
- `test_corrupt_state_fails_closed`: invalid JSON did not launch work.
- `test_missing_agent_fails_closed`: no executable, no session launched.
- `test_dirty_worktree_not_touched`: preexisting user file preserved.
- `test_false_done_without_progress_bounded`: repeated completion claims without progress stopped safely.
- `test_review_gate_requires_current_external_approval`: missing approval blocked completion; actual explicit fixture approval allowed it; changed source invalidated prior approval.
- `test_missing_verifier_is_not_a_pass_or_retry_loop`: missing verifier blocked without unnecessary agent launch.
- `test_cyclic_tasks_rejected`: invalid dependency graph rejected.
- `test_idle_watchdog`: silent stalled process terminated by watchdog.
- `test_estimated_cost_budget`: fixture token prices reached configured estimated expenditure limit.
- `test_unreported_usage_fails_closed`: missing usage stopped a metered run.
- `test_memory_watchdog`: process group exceeded configured RSS ceiling and was stopped.

Python syntax compilation passed for controller, tests, real smoke script and audit checker. Actual real-agent smoke was attempted: `BLOCKED: configured agent executable is not installed: codex` (exit 2). Doctor reported missing Codex, Gradle, XcodeGen, Xcode and local checkout. No authenticated AI request was made. No actual six-hour GS-AI execution started; no Android/iOS build, device test or visual completion was claimed. macOS support, service installation, actual provider accounting, and strict cgroup isolation remain unverified.

Audit schema gate separately exercised: rejected missing evidence and incomplete area coverage; accepted a complete fixture. This is schema verification only.

## Hardening-round verification
- All 25 controller integration cases at the supervisor/verification hardening revision exited successfully in two bounded parallel batches (13 + 12). After separating CLI authorization failures from project command errors, the two authorization tests passed again, and two additional diagnostic regression tests passed. Total distinct controller cases exercised: 27. Full final-suite rerun is not claimed; the affected diagnostic paths were specifically retested.
- New integration coverage: supervisor SIGKILL with a surviving child; controller SIGKILL/recovery; missing authorization preflight; agent authorization failure stops retry; command-level HTTP 401 does not stop the agent; classified diagnostics retain source locations without raw secrets; silent CPU-active work remains eligible; verifier source mutation aborts subsequent gates; changed symlinks are rejected; unsupported blocker claims cannot suppress repair.
- Six source-evidence unit tests passed: valid coverage, missing area, fabricated path, stale digest, cross-platform path, and symlink source. These are evidence schema and source-binding tests, not device testing.
- Two-session smoke harness executed with an explicit non-AI Python subprocess fixture: exit 0, two successful agent-command subprocesses, two independent gates passed, 30 fixture-reported tokens. This verifies the orchestration mechanism, not a live AI service. The actual configured Codex smoke attempt exited 2: executable not installed. No real agent session was launched.
- Host recheck: Linux/Debian 13 x86_64, Python and Git present; Codex/other agent CLIs and authenticated agent API unavailable, no checkout at the configured location, Gradle/Xcode/XcodeGen absent. `git ls-remote` against the repository failed with DNS resolution error (exit 128).
- Native Android/iOS builds, device tests, visual acceptance, macOS process monitoring and actual API billing remain unverified. Six-hour live project execution remains not started; no live-agent time consumed. Test logs included in the delivery archive, not tracked in the repository.

- 2026-12-02: Host launcher `test_host.py`: 12/12 passed on Debian Linux with real Git fixtures and subprocesses, including SIGKILL recovery, inherited lease, wait for orphan lease, dirty worktree protection, stale/failed smoke receipt rejection, expired deadline, manual STOP and auth rejection. Python compilation passed. Real agent smoke blocked; actual launch blocked. These are fixture tests, not AI execution or native verification.
