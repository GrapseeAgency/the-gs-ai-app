# Research
- OpenAI, Testing Agent Skills Systematically with Evals: https://developers.openai.com/blog/eval-skills — documents actual `codex exec --json --sandbox workspace-write` invocation and draining output without deadlocks.
- OpenAI, Build iterative repair loops with Codex: https://developers.openai.com/cookbook/examples/codex/build_iterative_repair_loops_with_codex — supports external repair/verification loops.
- OpenAI, Sandbox security: https://developers.openai.com/api/docs/guides/agents-api/environments/security — isolate workspaces and limit credentials/permissions.
- Repository primary sources inspected: AGENTS.md, android/app/build.gradle.kts, ios/README.md, Git tree and main ref via authorized connector.
- The installed CLI version and exact event schema cannot be validated here; run an authenticated smoke test on the target host before an extended run.

- OpenAI non-interactive mode: https://developers.openai.com/codex/noninteractive — official JSONL schema includes `turn.completed` usage input/output tokens and `turn.failed` / `error`.
- OpenAI CLI command reference: https://developers.openai.com/codex/cli/reference — `codex exec ... -` reads the prompt from stdin; `codex login status` checks existing authorization without logging credentials.
