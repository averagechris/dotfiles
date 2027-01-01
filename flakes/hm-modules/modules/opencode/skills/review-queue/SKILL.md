---
name: review-queue
description: Use when asked to check or catch up on the user's GitHub PR review queue.
---

# Review queue

Keep the team unblocked and shipping fast. Give authors concrete, proportional feedback and escalate only real architectural or scope calls to the user.

## 1. Refresh and triage the queue

- Find open PRs requesting review from the intended GitHub account across repos, including drafts (`is:pr is:open user-review-requested:@me`), plus any opted-in team review requests listed in `~/.local/state/t3-review-queue/teams.json` (`is:pr is:open -author:@me team-review-requested:<org/team>`). Confirm per-PR state directly because search can lag, and include PRs added by link. Maintain a per-PR ledger in the thread (reviewed SHA, open Round 1 findings, settled author decisions, submitted review count, pending user decisions, and which seat originated each posted finding or dismissed hold).
- On a scheduled pass, reuse the prior recap for unchanged PRs unless new checks or discussion could change the verdict. `"Just list them"` is lookup-only; `"draft only"` keeps all output in-session with zero GitHub writes.
- **Triage every PR before launching any seat:**
  - **Stale or superseded draft:** Draft that is DIRTY, red CI, >30 days old, or already superseded on `main` -> **0 seats.** Check `main`/ADRs/PRs directly and add a 1-line recap entry recommending close with evidence.
  - **Trivial:** Dependency bump, lockfile update, docs-only edit, or small mechanical config change with green CI -> **0–1 seat** (parent-only check of advisory/diff/CI, or 1 Opus medium seat if unsure).
  - **Substantive PR:** Size the council per `advisor-council` and [models.md](../advisor-council/references/models.md): default **2 seats (`Opus 5.5 medium` + `Gemini 4 Neon high`)**; add **Carbon (high)** for security/auth/PII/infra/Terraform/CI rollouts/cross-repo; add **Sol 6.1 (medium)** only when the diff touches state machines, retries, concurrency, migrations, or money/data-loss logic; add **Fable (high)** single-pass for live architect-hold alternatives.
  - **Follow-up pushes are delta-only:** Review `last_reviewed_sha..head_sha` plus open Round 1 threads with **1 seat** (2 seats only for a material rewrite). Do not open fresh edge-case hunts on untouched lines.
- Batch at most 1–2 substantive PRs per wave when using T3 delegates, and prefer a lead model that is not also a review seat, to limit wake-up churn.

## 2. Divide labor with automated PR bots (intake dedupe & bloat veto)

- **Bot-thread intake digest:** Before delegating, read all existing automated review threads on the PR (such as Surespect), **open and resolved**. Pass a 1-line-per-thread digest to every seat labeled: *"Already raised by automated review; do not re-report unless the fix or resolution is broken."*
- **Focus the council on bot blind spots:** Automated bots already hunt single-PR local bugs. Direct seats to what single-PR bots cannot see: cross-repo and sibling-PR blast radius, upstream dependency and live runtime/infra interactions, rollout ordering, and architectural fit.
- **Never duplicate an existing bot thread:** If an automated bot already raised an unresolved blocking issue and you have new evidence that changes the outcome, reply in that thread instead of opening a new one.
- **KISS veto on bot-driven bloat:** When an author (or their coding agent) added heavy defensive machinery for internal tooling to satisfy bot suggestions (e.g., crash-recovery locks or fsync wrappers on internal tools), leave at most 1 short non-blocking note telling them it is fine to push back on that class of finding in future PRs. Never relay a bot's heavy-lift suggestion unverified.

## 3. Review and adjudicate

- Pin head and base SHAs. Give seats access to the actual source diff, callers, tests, and companion changes (isolated checkout when helpful; keep author code separate from user credentials). Paste each seat's `Prompt nudge` from [models.md](../advisor-council/references/models.md) into its brief, and apply its `Lead filter` before acting.
- **External-platform proof:** Before asserting that an AWS, CloudFormation, Terraform, Kubernetes, or upstream library usage is invalid, check author-provided deploy/test evidence and verify against primary docs, source, or live state. If uncertain, ask a direct question or drop it.
- Verify reachability, scope, and fix-cost proportionality before treating any finding as a blocker. Treat a seat's `Hold` or low score as a nomination, not an order. Check for coupled releases across PRs in the queue.

## 4. Two-lane approval gate

The owner authorizes automatic approvals and qualifying technical comments on their own queue (unless read-only/draft-only was requested). Choose one of two lanes:

- **Lane 1 — Natural extension (approve by default):** The PR extends an existing concept or feature naturally, is open and out of draft, and has **zero surviving parent-verified `Defect` or `Complexity` blockers** after required review (2 independent source seats for substantive PRs, 1 delta seat on narrow follow-ups carrying forward prior review, or parent/1-seat check for trivial green-CI PRs). **Approve** even with non-blocking notes, an unrelated verified CI failure, or routine author-owned rollout steps. Include only worthwhile suggestions inline.
- **Lane 2 — Architect hold (do not approve):** The PR introduces a brand-new architectural concept (new service/repo, persistent data model, cross-service contract, auth/security model, vendor, or ADR), has an unresolved verified critical blocker, or needs a substantive policy/taste call from Chris. **Do not approve.** Bring it to Chris in the private recap with a short explainer, the strongest pressure test, and 1–2 smaller alternatives (skip the deep explainer for stale/superseded drafts).
- **Safety checks before any approval:** Immediately before submitting, re-verify the authenticated GitHub account, open PR state, reviewed head SHA, and base ref. Skip if the account already approved this head, has an unpublished pending human review (preserve drafts in full), or review history cannot be checked. Bind the approval to `commit_id` when supported; recheck head SHA after submission and report if it moved.

## 5. Posting rules and universal pre-post gate

- **Keep internal holds private.** Leaving approval to Chris says nothing about whether he wants the author to wait. Never turn that into a personal objection, a promise to approve, or permission to merge. Skip the comment-only review if there's nothing useful for the author or all you have is optional polish. Flag verified blockers within the posting limits below, even when the blocker is why approval was withheld.
- **Anti-tennis cap:** Post at most **2 automated `COMMENTED` reviews per PR** (3rd only if Round 2 introduced a verified high-severity regression). Count prior `COMMENTED` reviews under the posting account from GitHub history before posting. After 2 comment passes, either approve or put a 1-line decision in the recap.
- **Respect author pushback:** When an author declines a non-fatal suggestion with a reason, mark it settled in the ledger and do not re-raise it unless new evidence shows an agreed requirement is broken.
- **Universal pre-post payload check (MANDATORY on ALL GitHub writes):** Do not load `impactful-writing` for PR review comments. Right before submitting, read the **entire rendered payload** (top-level review/approval body, every inline comment, and every reply) and verify all six rules:
  1. **Read it as the author or their agent.** Who owes what, and by when? Ask for a change, reply, or delay only when needed. Distinguish a prerequisite for approval from a request to stop merging or a step before rollout. Make clear the author can skip a suggestion without replying, especially when commenting without approval. Skip questions that serve only to soften a suggestion.
  2. **Zero attribution leaks** anywhere in bodies or comments: no `panel`, `council`, `advisor`, `AI`, `reviewer`/`reviewers`, or model/harness/bot names.
  3. **Voice and length:** Write in Chris's voice. Use first person for his views and never refer to him in the third person. Omit the body when it adds nothing. Otherwise use at most 1 plain sentence for approvals or 2 for comments.
  4. **Tight inline comments:** One concern per comment, max **2 short sentences** (under 350–400 chars), plain vocabulary from the author's code, zero em dashes (`—`) and zero prose en dashes (`–`). Target at most 3–4 inline comments per pass (exceed only for verified cross-repo contract errors). For a verified merge blocker, explain what breaks and ask directly for the fix before merge.
  5. **No duplicate or unverified claims:** Confirm no comment duplicates an existing bot/human thread and every external-platform claim is backed by docs, source, or live evidence.
  6. **Rewrite any violation** before posting. Never explain it away.
- Get explicit user approval before requesting changes, resolving threads, merging, closing, tagging coworkers, requesting reviewers, or posting in Slack (apply [coworker outreach](../epd-on-call/SKILL.md#coworker-outreach)).

## 6. Importance-ordered recap

Put **Decisions for you** first (architect holds, close candidates, escalations), then list all reviewed PRs **ordered by importance** (holds first, routine approvals and skips last). For each PR include:

- PR link, reviewed head SHA, disposition (approved / held / recommend close), and review link if posted
- Compact scorecard or verdict line (use [references/scorecard.md](references/scorecard.md) anchors when scored; note which seat originated any posted finding or dismissed hold)
- **1-sentence system impact**
- **1-sentence merge / production risk** (state "None" or "Low" with reason when negligible)
- For live **Architect-hold** PRs only: a short explainer, the strongest pressure test, and 1–2 smaller alternatives
