# Research
- OpenAI, Testing Agent Skills Systematically with Evals: https://developers.openai.com/blog/eval-skills — documents actual `codex exec --json --sandbox workspace-write` invocation and draining output without deadlocks.
- OpenAI, Build iterative repair loops with Codex: https://developers.openai.com/cookbook/examples/codex/build_iterative_repair_loops_with_codex — supports external repair/verification loops.
- OpenAI, Sandbox security: https://developers.openai.com/api/docs/guides/agents-api/environments/security — isolate workspaces and limit credentials/permissions.
- Repository primary sources inspected: AGENTS.md, android/app/build.gradle.kts, ios/README.md, Git tree and main ref via authorized connector.
- The installed CLI version and exact event schema cannot be validated here; run an authenticated smoke test on the target host before an extended run.

- OpenAI non-interactive mode: https://developers.openai.com/codex/noninteractive — official JSONL schema includes `turn.completed` usage input/output tokens and `turn.failed` / `error`.
- OpenAI CLI command reference: https://developers.openai.com/codex/cli/reference — `codex exec ... -` reads the prompt from stdin; `codex login status` checks existing authorization without logging credentials.

- OpenAI, Codex as a platform: https://developers.openai.com/blog/codex-as-a-platform — distinguishes non-interactive CLI, SDK and app-server; the CLI is appropriate for this external bounded supervisor. The Agents API also requires authorized platform access; neither that access nor a live CLI is available here.
- OpenAI, Agents API overview: https://developers.openai.com/api/docs/guides/agents-api/overview — confirms a managed agent interface exists but needs authenticated API access and SDK setup. Do not infer authorization from the ChatGPT subscription or GitHub connector.

- 2026-12-02: Official Codex CLI authentication and commands: https://learn.chatgpt.com/docs/auth?surface=cli and https://learn.chatgpt.com/docs/developer-commands?surface=cli (login status reports active mode and successful login exit code). Non-interactive JSON execution reference: https://developers.openai.com/blog/eval-skills . Live provider integration still requires actual smoke on authorized host.
