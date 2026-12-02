# Autonomous execution controller

A working external Python controller, with a GS-AI native-only project profile. The controller is not a chat prompt or a simulated agent. It launches separate executable processes, verifies their output using operator-defined gates, and starts fresh sessions until verification passes, the budget expires, work is blocked, or you stop it.

## Host prerequisites

- Python 3.10+ and Git on Linux or macOS; POSIX filesystem supporting flock. Tested on Debian Linux with Python 3.13.5. macOS process monitoring is implemented but has not been exercised here; Windows is not supported.
- An installed and already authorized Codex CLI (`codex login status`). The configured authorization probe must succeed before an agent session is launched. The CLI adapter uses `codex exec --json --sandbox workspace-write -`. The controller does not install the CLI, transfer ChatGPT credentials, or bypass approvals. Review trusted project configuration and sandbox/network restrictions before running.
- An authorized clean local GS-AI checkout. Use a dedicated worktree so existing work is protected. No automatic remote push occurs. The controller blocks on dirty initial worktree or out-of-scope changes rather than resetting anything.
- Android: installed compatible Gradle, Android SDK and build dependencies; inspect the tracked wrapper properties for the Gradle version. iOS: macOS, Xcode, XcodeGen, simulator and any needed native framework; adjust the configured simulator destination before starting. For both platforms in one run, a suitably provisioned Mac is a practical choice.

## Run

Extract this ZIP OUTSIDE the repository, e.g. `~/gs-autonomous/`. The hidden `.autonomous/` directory contains the controller and project records. Change into that directory's parent. Substitute the actual absolute path to your clean authorized checkout below.

```sh
cd ~/gs-autonomous
python3 .autonomous/test_controller.py
python3 .autonomous/test_audit_check.py
python3 .autonomous/controller.py --project /path/to/the-gs-ai-app doctor
python3 .autonomous/smoke_real.py
```

The real smoke now requires two separately launched successful agent processes and independent continuation gates in a disposable Git repository. Only if the real-agent smoke passes, review `.autonomous/CONFIG.json` (especially CLI, test commands, simulator, resource limits, account expenditure) and start:

```sh
python3 .autonomous/controller.py --project /path/to/the-gs-ai-app run
```

This single command launches successive independent CLI processes. It exits early on verified completion or a genuine blocker; it does not intentionally consume the entire six hours. The six-hour deadline starts when the actual worktree is initialized; downtime counts toward it. Keep this process running on a durable host. Optional Linux systemd service template is provided; install only after inspecting its paths and permissions. Nothing has been installed as a service on the delivery host.

From a second terminal in the same directory:

```sh
python3 .autonomous/controller.py status
python3 .autonomous/controller.py stop
python3 .autonomous/controller.py --project /path/to/the-gs-ai-app resume
```

Ctrl-C/SIGTERM also requests a stop. A forced controller kill causes the independent watchdog to stop the child process group, retain a lease during cleanup, and preserve a checkpoint. If the watchdog itself is killed, the parent terminates its process group and checks that no live members remain before relaunching. Resume continues from that saved state; it does not replenish the original budget. If an operator must change immutable configuration or extend a budget, preserve the old control directory and deliberately initialize a new run, after securing all existing changes and reviewing the new baseline.

## Completion and review

The controller executes trusted build/test gates itself and checks the source fingerprint before and after them. It checks the allowed path scope against the starting commit. Failed checks create corrective queue tasks. Agents can report additional defects and advisory blockers but cannot mark tasks verified or suppress required checks. The GS-AI audit gate checks each required area, actual source paths, and SHA-256 fingerprints; it does NOT verify actual appearance. Verification stops immediately if a gate mutates source. The final manual review gate is required because static checks do not prove a visual defect is fixed. Review device screenshots, interaction recordings, accessibility results, test logs and native changes. Only then record evidence:

```sh
python3 .autonomous/controller.py --project /path/to/the-gs-ai-app approve-review --gate native-review --evidence 'Reference to actual reviewed test and device evidence' --approve
python3 .autonomous/controller.py --project /path/to/the-gs-ai-app resume
```

This records approval bound to the exact current source fingerprint. Later source changes invalidate it. Do not approve merely to make the controller exit successfully. If remaining gates need unavailable toolchains or manual review, the controller stops as blocked instead of manufacturing work.

## Records and limits

All authoritative state lives outside the agent workspace. `STATE.json` is updated atomically; `TASKS.json` and `CHECKPOINT.md` are mirrors. The other Markdown records store objectives, operational instructions, findings, research, decisions, errors and verification evidence. `logs/` contains process result JSON, event metadata, bounded diagnostic categories, safe source locations and hashes rather than raw command output. The controller never records arbitrary compiler text or HTTP bodies. Temporary prompt files are removed on ordinary completion/recovery. Agent reports are untrusted and known secret patterns are scrubbed; avoid including secrets in reports, command arguments or any project evidence. No authentication token is required in these records.

Default six hours, one writer, 30-minute sessions, bounded retries and stalled/no-progress checks (CPU-active silent processes are not treated as idle), 4 GiB process-group RSS target, per-process-group and aggregate estimated CPU budgets. CPU/RSS monitoring is sampled and only covers processes that remain in the group; strict resource isolation requires OS/cgroup/container limits, and subprocesses that deliberately escape the group are not controlled by this watchdog. Use a dedicated sandboxed OS user or VM. The external controller is not a hostile-code security boundary. Do not run untrusted verifier scripts with broad permissions. Test commands should be independently reviewed or housed in a trusted location outside the agent workspace.

Token and estimated expenditure limits are optional and disabled by default because account/model pricing and authorization were not provided. Configure `token_budget`, `cost_budget_usd`, `input_usd_per_million`, and `output_usd_per_million` before the first run if needed. Usage is derived from CLI completed-turn events, and an interrupted or unmetered session fails closed when metering is enabled. It cannot cap an in-flight provider request or know actual billing; enforce any hard financial cap through the provider/account. Default accounting charges cached input at the configured full input rate conservatively. Do not use a paid API without authorization.

To use a different project, copy the control directory before initialization, replace OBJECTIVES.md, CONFIG.json, TASKS.json and initial technical records. Choose operator-controlled argv commands and scope prefixes, plus independent review if needed. Directory prefixes end with `/`; other entries match exact paths. Agent commands must consume the prompt on stdin. `{control}` and `{project}` substitutions are supported in command arguments. No shell is invoked by the controller. The supplied adapter parses Codex JSONL usage; a different agent's usage protocol needs an adapter. A missing toolchain, unverified manual evidence, repeated failures or unknown usage should not be treated as completion.

## Delivery verification status

Subprocess integration tests use temporary Git repositories and explicit executable fixtures, never a pretend AI service. Real agent smoke is separate. The delivery environment has no installed Codex CLI, no authenticated agent API, no local GS-AI checkout and no native toolchains; the actual six-hour native run has not started. `VERIFICATION.md` records what was exercised and what remains unverified.

## Live host launch

Use the [host launcher instructions](HOST.md) to require a real authenticated two-session smoke test, launch a detached supervisor on an authorized durable host, inspect status, stop and resume. Scheduled ChatGPT tasks are not a verified coding runtime.
