# Council roster

Inside T3 Code (any host where a T3 `delegate_task` tool is listed, including deferred tools such as Claude Code's `mcp__t3-code__delegate_task`), launch every council seat and subagent through [T3 Code delegation](#t3-code-delegation). Never use `review.sh`, `opencode run`, `codex exec`, or native `Agent`/`spawn_agent` inside T3 (only use `review-daybreak.sh` if T3 cannot select Daybreak Blue). Outside T3 Code, prefer native subagent delegation in your current harness whenever it has direct access to the requested model, and use [standalone OpenCode reviews](#standalone-opencode-reviews) for models outside your harness.

Give every seat the same proof bar and permission to flag any verified defect outside its primary lens. Do not apply numeric score weights or offsets. When drafting a seat, paste its **Prompt nudge** into its brief; when adjudicating its output, apply its **Lead filter** before acting.

| Advisor | Selection | Role & primary lens | Prompt nudge (paste into seat brief) | Lead filter (apply before acting) |
| --- | --- | --- | --- | --- |
| **Claude Opus 5.5** | `claudeAgent` `claude-opus-5-5` (or `openrouter/anthropic/claude-opus-5.5`), `medium` routine / `high` design | **Default seat.** Design fit, public boundaries, human-reviewer bar, and simplicity veto. | Judge design fit, public boundaries, and KISS; raise a `Complexity` blocker when code is over-engineered or can be deleted/simplified. | Strongest human-maintainer taste; verify its simplicity vetoes and act on concrete smells it softens into notes. |
| **Gemini 4 Neon** | `opencode` `openrouter/~google/gemini-neon-latest` (or `openrouter/google/gemini-4-neon`), `high` | **Default seat (pilot).** Systems/runtime paths, cross-repo interactions, and operational leverage. | Trace reachable runtime, cross-repo, and operational failure paths; skip speculative local hardening. | Pilot default alongside Opus 5.5; log unique verified catches per pass and verify file/line proof. |
| **Gemini 4 Carbon** | `openrouter/google/gemini-4-carbon`, `high` | **Escalation seat.** Add for security, auth/credentials, PII, infra/Terraform, CI rollouts, cross-repo changes, or 1-vs-1 dissent. | Focus on security, credentials, deployment drift, and cross-system runtime traps; verify cloud/platform claims against docs or live state. | Act on concrete catches rather than routine 96-99 scores; on auth/session PRs verify credential retention and logs. |
| **GPT-6.1 Sol** | Codex `gpt-6.1-sol`, `medium` | **Specialist seat.** Add when the diff touches state machines, retries, concurrency, migrations, or money/data-loss logic. | Flag only failures reachable in production and name the trigger. Do not propose new state, locks, or recovery machinery unless data loss or security is at stake. | Before accepting a Sol finding, name the concrete production trigger and confirm the fix is smaller than the risk. Otherwise drop it. |
| **GPT-6.2 Sol** | Codex `gpt-6.2-sol`, `high` | **Explicit escalation only.** Deep bug-hunt or high-stakes proof on request. Not a routine default. | Flag only failures reachable in production and name the trigger. Do not propose new state, locks, or recovery machinery unless data loss or security is at stake. | Grades 10-20 points harsher and over-flags edge cases. Require a named production trigger and confirm the fix is smaller than the risk, else drop it. |
| **GPT-6.3 Astra** | Codex `gpt-6.3-astra` when listed, otherwise `opencode` `openrouter/openai/gpt-6.3-astra`, `high` | **Explicit escalation only.** Single-pass deep architecture, concurrency, or security proof. | Same production-reachability and no-speculative-machinery bar as Sol. | Same binary trigger-and-proportionality gate as Sol; never pair alongside Sol. |
| **Claude Fable 5.2** | `claudeAgent` `claude-fable-5-2` (or `openrouter/anthropic/claude-fable-5.2`), `high` | **Architect-hold & full-council seat.** Open-ended design alternatives and pressure-testing. | Pressure-test the core approach and propose 1-2 smaller alternatives; skip local line nits. | Single-pass only. Check [provider retention terms](https://openrouter.ai/anthropic/claude-fable-5.2) if routed via OpenRouter instead of Claude directly. |
| **Daybreak Blue** | Codex CLI `gpt-6-sol`, `high` | **Optional security seat.** Defensive security review of approved evidence. | Focus on concrete threat models, exploit paths, and defensive regression checks. | Security-specific; skip for ordinary code or workflow reviews. |

## T3 Code delegation

For Astra, honor an explicit provider. Otherwise check `orchestrator_capabilities` for the active account and prefer native Codex when it lists GPT-6.3 Astra. If not, select the exact OpenCode route above when available. Report an unavailable request rather than using a floating alias, downgrading or switching a requested provider.

- Use `delegate_task` for **all** council seats (`claudeAgent`, `codex`, `opencode`) and other subagents inside T3 Code.
- Call `orchestrator_capabilities` once per thread before the first delegation. For `claudeAgent` seats set `target.options.effort`; for `opencode` seats pass the exact model ID without `#` and set `target.options.variant`; for `codex` seats set `target.options.reasoningEffort`.
- Prefer running the lead on a model that is not also a review seat when possible. Use shared T3 delegates (the default) for working-copy reviews, or give an absolute path to an isolated checkout with exact base and head commits. Ask for read-only inspection with file and line evidence. Exclude secrets and customer data.
- Private repository visibility alone does not block this route. If a provider/model is unavailable or cannot read the checkout, report the exact error rather than falling back to `review.sh` or `opencode run`. Follow T3's completion handoff without polling.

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

Use this route **only outside T3 Code** (when no T3 `delegate_task` tool is listed) for seats your current harness cannot delegate natively. The runner exits with an error when it detects a T3-hosted agent. Check the endpoint's terms and the task's data policy before sharing material. Run the bundled script from the target repository (or pass `--source DIRECTORY`). It needs Bash, jq, and OpenCode 2.x, and uses `OPENROUTER_API_KEY` or the host's readable agenix OpenRouter key.

By default, the runner detects the current `jj` or `git` repository root (or uses `--source DIRECTORY`) and runs OpenCode with your configured tools so seats can inspect diffs, callers, and tests directly. Pass `--no-source` explicitly for excerpt-only, design, or smoke-test reviews.

```sh
bash /path/to/advisor-council/scripts/review.sh \
  'openrouter/google/gemini-4-carbon#high' \
  'Review head against main@origin independently. Stay read-only. Trace affected callers and tests.'
```

Exclude secrets and customer data. Launch in a managed background process without wrapper timeouts unless the task has a deadline; retry a transient failure once. Pass `--zdr` or `--deny-data-collection` before the model when required; report blocked seats without loosening restrictions or substituting silently.
