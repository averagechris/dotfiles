---
name: advisor-council
description: Get independent reviews during consequential planning and implementation, before signing off on substantial work, or when the user asks for an advisor or panel.
---

# Advisor council

We are a startup: simplicity carries equal weight with catching real bugs. Reject pedantry and defensive machinery that does not earn its complexity cost.

1. **Choose reviewers.** Use the council before committing to a consequential design and before marking substantial work ready. Skip it for PR descriptions, runbook prose, comments, docs-only edits, or small mechanical changes; verify commands and queries directly instead.
   - **Routine consequential work:** Start with **2 seats (`Opus 5.5` and `Gemini 4 Neon`)** per [references/models.md](references/models.md).
   - **Targeted escalations (add 1 seat as needed):**
     - **Gemini 4 Carbon (high):** security, auth or credentials, PII, infra/Terraform, CI rollouts, cross-repo changes, or unresolved 1-vs-1 dissent.
     - **GPT-6.1 Sol (medium):** complex state machines, retries, concurrency, migrations, or money/data-loss paths.
     - **Claude Fable 5.2 (high):** single-pass design alternatives and architect-hold pressure tests.
     - **GPT-6.2 Sol / GPT-6.3 Astra (high):** explicit request for a deep bug-hunt or security proof.
   - **Full council:** Single-pass audit when explicitly requested or for major architecture choices. Do not iterate a full council across rounds.
   Honor any user-requested lineup. Give each reviewer fresh context and collect independent, read-only findings in parallel before sharing verdicts.
2. **Frame the decision and apply per-seat calibration.** Give each reviewer the goal, acceptance criteria, constraints, pinned diff/revision, callers, config, and tests. Read [references/models.md](references/models.md): **paste each drafted seat's `Prompt nudge` into its brief, and apply its `Lead filter` before acting on its findings.** Ask reviewers to challenge complexity and name a simpler alternative. On follow-up rounds, state intentional scope boundaries plainly and ask whether they leave broken invariants or regressions.
3. **Give reviewers the implementation.** Give each authorized reviewer the local checkout and revision, including for private source. Exclude secrets and customer data. Ask each seat to list the evidence it inspected and any missing context.
   - **Inside T3 Code:** Route every seat through `delegate_task` per [T3 Code delegation](references/models.md#t3-code-delegation).
   - **Outside T3 Code:** Prefer native subagent delegation in your current harness whenever it has direct access to the requested model; for models outside your harness (such as OpenRouter seats), use `scripts/review.sh` per [standalone OpenCode reviews](references/models.md#standalone-opencode-reviews).
4. **Require proof, external verification, and simplicity parity.** Ask each seat for a verdict (`Ship`, `Ship with notes`, or `Hold`), confidence (`High`, `Medium`, or `Low`), 0 to 100 scores when requested (shared anchors: `90+` ship as-is, `75-89` ship after named fixes or minor notes, `<75` wrong approach, serious reachable defect, or disproportionate complexity), inspected evidence, and typed findings:
   - **Defect:** Exact file and line, a reachable path in the actual system (respecting schema constraints and prod vs internal/dev context), concrete evidence, material consequence, and rough fix cost. Speculative hardening and narrow collisions without severe security or data-loss impact belong in `Note`.
   - **External-platform claims:** Claims about cloud APIs, IaC schemas, Kubernetes, or upstream libraries require primary docs, source/CLI verification, or live evidence (check author-provided deploy evidence first). Never assert platform invalidity from memory; ask a question or drop it.
   - **Complexity:** Co-equal with `Defect`. Concrete bloat, test-mock workarounds in production code, private-API coupling, scope creep, or a named smaller alternative/deletion.
   - **Note:** Optional polish (at most 2 per seat). Notes never block and never trigger another round.
   For credential or session changes, trace tokens and bearer handles through backend, serializer, config, and logs with synthetic values; treat readable secret/token exposure as a `Defect`.
5. **Adjudicate as the parent.** The parent owns severity; a seat's `Hold` or low score is a nomination, not an order.
   - Apply the seat's `Lead filter` from [references/models.md](references/models.md) and check three things before writing code: is it reachable, is it in scope, and does the fix carry its complexity weight? Dismiss anything that fails with a 1-line evidence note.
   - Numeric scores are visibility and trend signal, never an automatic veto. Never run another round solely to chase a higher score once verified blockers are zero.
   - In the existing private handoff or requested scorecard, record `Council impact:` once per change. Credit each seat's unique verified findings and the decisions they changed. List shared findings once, excluding existing bot comments and repeats across rounds. Say `none` if no finding changed a decision. No separate messages, external posts, or tracking files.
   - **Complexity tripwire:** If review fixes add substantial code, new state/reconciliation machinery, or trigger a verified `Complexity` finding, stop bolting on guards. Simplify, split, or ask the user a short two-option question.
   - Before calling substantial code ready, have at least two independent models review the final behavior unless the user asks for one. Carry forward validated coverage for unaffected behavior.
6. **Run tight rounds and stop cleanly.** Default to **2 rounds** (Round 1 full diff; Round 2 delta-only `round1_sha..head_sha` plus prior fixes, no fresh edge-case hunts on untouched lines). Round 3 runs autonomously only to verify a parent-verified blocker. Before Round 4 or later, check in with the user in 3 lines listing open verified blockers and net diff growth since Round 1. Stop automatically when zero verified blockers remain and required reviews are complete, or when two consecutive fix rounds resolve no blocker. Prose/doc edits never reset code signoff. Report the first applicable outcome:
   - **Blocked:** A verified blocker or required review remains.
   - **Ready with noted dissent:** Required reviews complete and zero verified blockers remain, with a 1-line dismissal for any seat Hold or low score.
   - **Ready:** Required reviews complete and zero verified blockers remain.
7. **Communicate cleanly.** Follow T3's completion handoff without play-by-play progress tallies; synthesize once the round finishes and surface genuine human calls in one short, plain-English message leading with the decision and recommendation. Consolidate verified findings before any authorized external post and apply the [coworker outreach rule](../epd-on-call/SKILL.md#coworker-outreach).

For authorized defensive security reviews, use Gemini Carbon or [Daybreak Blue](references/models.md#daybreak-blue-from-opencode). If a reviewer declines, report the gap and continue with permitted analysis.
