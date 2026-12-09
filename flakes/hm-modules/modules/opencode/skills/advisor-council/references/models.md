# Council roster

When running inside T3 Code (any host and harness: a T3 `delegate_task` tool is listed, including deferred tools such as Claude Code's `mcp__t3-code__delegate_task`), launch every council seat and subagent through [T3 Code delegation](#t3-code-delegation). This includes both Codex/OpenAI and OpenCode/OpenRouter seats. Never use `review.sh`, `opencode run`, `codex exec`, or native delegation inside T3 (only use `review-daybreak.sh` if T3 cannot select Daybreak Blue). Outside T3 Code, use native Codex delegation for OpenAI seats and [standalone OpenCode reviews](#standalone-opencode-reviews) for OpenRouter seats. The public IDs do not guarantee runtime access.

Give every seat the same proof bar and permission to flag any verified defect outside its primary lens. Do not apply numeric score weights or offsets; use the primary lenses and observed tendencies below to frame questions and adjudicate findings.

| Advisor | Selection | Primary lens | Observed tendency (for parent adjudication, Dec 2026) |
| --- | --- | --- | --- |
| **Claude Opus 5.5** | `openrouter/anthropic/claude-opus-5.5#high` | Default seat. Design fit, public boundaries, human-reviewer bar, and simplicity veto. Always ask: what can be deleted, split, or simplified? | Strongest match for human maintainer taste. Often files real smells (mock hacks, private attrs, bloat) as non-blocking unless explicitly asked to raise `Complexity` blockers. |
| **GPT-6.2 Sol** | Codex `gpt-6.2-sol`, high | Default seat. Reachable failure paths, state/retry/concurrency bugs, query logic, and test integrity. | Sharp analytical bug-catcher, but grades ~10 to 20 points harsher than other seats and labels narrow or contrived edge cases as blockers. Verify schema reachability and fix-cost proportionality before writing code. |
| **Gemini 4 Carbon** | `openrouter/google/gemini-4-carbon#high` | Escalation seat (default 3rd seat for security, infra/Terraform, cross-repo, or 1-vs-1 dissent). Security, deployment drift, and cross-system runtime traps. | Catches infra/runtime traps other seats miss, but routine code scores cluster at 96 to 99. Act on its concrete catches rather than its raw score. |
| **GPT-6.2 Astra** | Codex `gpt-6.2-astra`, high | Single-pass escalation for deep architecture, concurrency, or security proofs. | Same family and harsh calibration as Sol. Do not pair alongside Sol in routine review loops; apply the same reachability and proportionality gate. |
| **Claude Fable 5.2** | `openrouter/anthropic/claude-fable-5.2#high` | Open-ended design alternatives, simplicity, and full-council audits. Check [provider retention terms](https://openrouter.ai/anthropic/claude-fable-5.2) before including work material. | Useful for independent framing and single-pass full council. Do not iterate across rounds. |
| **Gemini 4 Neon** | `openrouter/google/gemini-4-neon`, effort from live catalog | Trial seat or explicit full-council single pass. Verify entry and variant before use. | Alternative perspective on single-pass full council. Do not iterate across rounds. |
| **Daybreak Blue** | Codex CLI `gpt-6-sol`, high | Optional defensive security review of approved evidence. | Security-specific; skip for ordinary code or workflow reviews. |

## T3 Code delegation

- Whenever a T3 `delegate_task` tool is listed (Claude Code lists it as the deferred `mcp__t3-code__delegate_task`; load it with ToolSearch), use it for **all** council seats (both `codex` and `opencode` providers) and all other subagents. Do not call `review.sh`, `opencode run`, `codex exec`, or native `Agent`/`spawn_agent` inside T3 (only use `review-daybreak.sh` if T3 cannot select Daybreak Blue).
- Consult `orchestrator_capabilities` once before the first delegation, and search if the short list omits an exact seat. For `opencode` seats, pass the roster's exact model ID without the `#` suffix and set `target.options.variant` to the requested effort. For `codex` seats, set `target.options.reasoningEffort` to the requested effort.
- Use shared T3 delegates (the default) for working-copy reviews so seats see live unpublished edits, or give an absolute path to a prepared checkout or PR worktree with the exact base and head commits. Ask for read-only inspection of the diff, affected callers, and tests with file and line evidence. Exclude secrets and customer data.
- Private repository visibility alone does not block this route or require excerpts. If a seat cannot read the checkout or the requested provider/model is unavailable, report the exact error rather than falling back to `review.sh` or `opencode run`. Follow T3's completion handoff for running delegates.

## Daybreak Blue from OpenCode

For defensive reviews, OpenCode can call Codex CLI through the bundled
`scripts/review-daybreak.sh`. Prepare the review question and approved excerpts
as text on standard input. Use it for threat modeling, security findings,
remediation, and defensive regression checks.

```sh
bash scripts/review-daybreak.sh --login
bash scripts/review-daybreak.sh < approved-review.txt
```

This seat requires `jq`, a Daybreak-enabled account, and a Codex CLI that
supports `--cyber-access-program`. In the executor that will run the review,
check `command -v codex`, `codex --version`, and `codex exec --help`. Consult
the guide for current model and account eligibility.

The login command stores credentials in a dedicated Codex home under
`${XDG_STATE_HOME:-$HOME/.local/state}/opencode/daybreak-codex`. Reserve that
directory for the advisor. The runner requests `daybreak_blue` with `gpt-6-sol`
in an ephemeral, read-only session. Shell tools, web search, agents, apps,
plugins, and hooks are disabled. OpenCode owns implementation and verification.
Record the seat as unavailable if the account or CLI rejects it.
[Daybreak CLI guide](https://help.openai.com/en/articles/20001607-using-daybreak-in-codex-cli)

## Standalone OpenCode reviews

Use this route **only outside T3 Code** (direct Codex CLI/desktop, Claude Code, or Codex Cloud, where no T3 `delegate_task` tool is listed). The runner also exits with an error when it detects a T3-hosted agent. Check the endpoint's terms and the task's data policy before sharing material. Run the bundled script from the target repository (resolving its path relative to this file), or pass `--source DIRECTORY`. It needs Bash, jq, and OpenCode 2.x, and uses `OPENROUTER_API_KEY` or the host's readable agenix OpenRouter key.

By default, the runner detects the current `jj` or `git` repository root (or uses `--source DIRECTORY`) and runs OpenCode with your normal configured OpenCode rules, tools, and shell access so seats can inspect diffs, callers, and tests directly (trusting the review prompt's read-only instructions). If invoked outside a repository without `--source` or `--no-source`, it exits with an error rather than running blind. Pass `--no-source` explicitly for excerpt-only, design, or smoke-test reviews (isolated clean home with tools denied).

```sh
bash /path/to/advisor-council/scripts/review.sh \
  'openrouter/google/gemini-4-carbon#high' \
  'Review head against main@origin independently. Stay read-only. Trace affected callers and tests.'
```

Optional positional file arguments attach extra files when useful. Exclude secrets and customer data from the review scope. The runner supplies the explicit reasoning variant when the local catalog is stale. Verify trial selections such as Neon against the current catalog first. If a seat cannot access the source, verify the path on its executor and report the actual error.

Launch the runner in a managed background process and keep its process handle.
Use short tool yields and poll the same process while the other seats work.
Avoid wrapper timeouts unless the task has a deadline. High-effort reviews can
take several minutes without new output, so let quiet seats finish after other
reviews return. The runner reports status on stderr and the completed review on
stdout. Use the process exit to confirm the outcome. Retry a transient failure
once with the same model, effort, and routing when useful. If a task deadline
ends the wait, report the seat as interrupted and say which deadline applied.

Normal routing inherits OpenRouter's account and key policies. Pass `--zdr` or `--deny-data-collection` before the model when the material requires those restrictions. The two controls are independent. Carbon can be reachable under normal routing and have no eligible endpoint under `--zdr`. If a required filter blocks a seat, report it as unavailable without retrying under looser restrictions.

Cloud and Dot sessions need their own executor, CLI, and provider access. A Dot shared install may be at `/workspace/shared/cloud-tools/bin/opencode`. An authentication error from the runner means the selected key needs attention. Saved OpenCode credentials are outside the isolated session. Report blocked seats without substituting. For Daybreak, record the model and tier.
