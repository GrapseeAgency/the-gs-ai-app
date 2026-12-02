# Live execution on an authorized host

The Python controller in this repository is an external process supervisor, not a ChatGPT scheduled task. The scheduled runs observed on 2026-12-02 produced no new commits after the interactive session. They are not evidence of coding execution. This launcher requires real agent authentication and a successful two-process smoke test before it starts the six-hour project budget.

## Provisioning (operator runs these commands)

Use a persistent Linux or macOS computer, with power/network available and your existing authorized Git and Codex credentials. For Android and iOS build verification on the same machine, use macOS with the SDKs, Xcode, XcodeGen and compatible Gradle installed. The launcher does not install packages, authenticate, purchase credits, disable sandbox protections, or transfer credentials. Review the CLI's user configuration and account usage policy before launch. The project checkout must be dedicated and clean. The trusted controller must be outside that checkout.

If no checkout exists, clone the repository on that host:

```sh
git clone https://github.com/GrapseeAgency/the-gs-ai-app.git ~/gs-ai-work
mkdir -p ~/gs-ai-control
cp -R ~/gs-ai-work/.autonomous ~/gs-ai-control/
```

Do not overwrite an existing control directory: its state is the authoritative record of an unfinished run. Use the current repository revision so its project checkpoint is up to date. If Codex is not installed, follow the official CLI installation guide (https://learn.chatgpt.com/docs/codex/cli). If not already logged in, authenticate yourself using `codex login` and the ChatGPT account authorized for this work. `codex login status` reports the active authentication mode. The launcher requires ChatGPT mode and refuses an API-key environment; it does not guarantee the provider's account-level spending or usage limits. Do not enable paid credits unless separately authorized. Adjust the configuration for available SDKs and verification tools before the first smoke test. The initial execution budget may be reduced, but cannot exceed 21,600 seconds.

```sh
cd ~/gs-ai-control
python3 .autonomous/host.py --project ~/gs-ai-work doctor
python3 .autonomous/host.py --project ~/gs-ai-work live-smoke
python3 .autonomous/host.py --project ~/gs-ai-work start --detach
```

The smoke test launches two real Codex processes in a disposable Git repository and checks their distinct file outputs. The launch receipt is bound to the configured CLI identity, controller sources and policy. A failed smoke removes the receipt. A changed configuration or CLI version requires a fresh smoke. This is a launch prerequisite, not a substitute for project verification. The deadline starts with controller initialization, not during the smoke. `--require-verifiers` may be added to preflight/start to reject hosts missing any configured verifier executable; otherwise unavailable gates remain explicitly unverified and independent actionable work can proceed.

The detached supervisor holds an exclusive host lease, waits for an orphaned controller's lease during crash recovery and restarts abnormal controller termination at most three times (four attempts total), preserving the original deadline. A controlled blocker, manual stop, verified completion or budget exhaustion ends supervision. The controller itself manages individual agent sessions and re-verification. Detached processes are independent of the launching terminal but do not survive host shutdown/reboot or all logout policies. Keep the computer awake and network-connected, or configure an operator-managed OS user service. The example service is not automatically installed. No chat task is needed.

## Observe, stop and resume

```sh
python3 .autonomous/host.py status
python3 .autonomous/host.py stop
python3 .autonomous/host.py --project ~/gs-ai-work resume --detach
```

`status` reports the actual host lease, controller state, completed session count, last process result and remaining wall-time budget. `logs/host.log` and `logs/events.jsonl` hold launch and execution records. STOP is cooperative and persisted; the current worker is terminated by the controller's watchdog. Wait for the host lease to be released before resuming. Resume never grants a new six-hour allowance. After a reboot or host crash, use the same directory and checkout, and resume only within the original deadline. A missing credential or an unsafe/mismatched configuration is a blocker, not a reason to bypass approvals.

## Repository publication

The controller deliberately leaves native changes in the dedicated worktree for review. It does not push them automatically, and it does not modify CI/web or authentication policy. Inspect `git diff` and the independent verification records before committing and using the existing authorized, non-force Git push workflow. Review and preserve any concurrent main changes. A remote commit is evidence of publication, not automatically evidence of functional correctness. Do not approve the manual visual gate until actual device evidence is available. If you require unattended remote publication, separately authorize a reviewed publishing policy; this launcher does not silently publish unreviewed changes.

## Delivery status

This host launcher was exercised with real subprocesses and temporary Git fixtures, including supervisor death and restart, stale smoke receipts, existing-work preservation, budget expiry, concurrent launch prevention and authentication rejection. No fixture is a real AI agent. The delivery container has no Codex executable, authorized local CLI/API session or checkout; DNS access to GitHub fails from the container. Its connected GitHub service can write repository files, but that authorization does not provide a local agent runtime. Consequently the real two-session smoke and six-hour native development loop remain blocked until an authorized durable host is provisioned. The launcher cannot convert a temporary chat sandbox into a persistent execution machine.
