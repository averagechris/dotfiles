---
name: epd-on-call
description: Run EPD primary or secondary on-call from a thread. Use for a shift kickoff, a repeat triage pass, Slack and Linear intake, incident support, or an EPD on-call handoff.
---

# EPD on-call

Start a read-only pass immediately when invoked. In the same thread, "run another pass" resumes from the last digest. Honor a requested watch window or cadence. A normal invocation runs one pass and returns. Set up a recurring or unattended run only when requested.

## Start the shift

- Use the authenticated work workspace. If sources are absent from the thread, search Slack for `"on-call guide"` to find the canonical SDLC incident, primary, and secondary guides. Search for `"on-call issues"` to locate the engineering discussion, the alert intake channel, and the Linear view. Search for `EPD "weekly update"`, including bot posts and sorting newest first, to find the roster. Read the linked guides and keep the source links in the thread for the shift. Use Notion for discovery if the first search misses, and prefer the SDLC guides when versions conflict.
- Confirm the current rotation, overrides, active pages, and any outgoing handoff. Treat the weekly post as a roster snapshot. Use PagerDuty for live schedule and page status. If roster or source access is uncertain, keep checking what you can and identify the gaps.
- Check access gaps once per shift. Verify PagerDuty schedule and phone delivery with the user, Datadog monitors and logs, production access tooling and Kubernetes contexts, alert channels, and the linked infrastructure runbooks. Distinguish a configured context from verified production access. Ask before triggering a test page.

## Run each pass

1. **Check pages and active incidents first.** Read triggered and acknowledged PagerDuty incidents if available. Read the incident channel and relevant incident threads. Also check Datadog paging monitors with `pup monitors search --read-only --query 'notification:pagerduty-*' --per-page 100`. Compare returned rows with `metadata.total_count` and page as needed. Verify PagerDuty coverage independently of Datadog monitor status. See [Respond to a page or incident](#respond-to-a-page-or-incident).
2. **Check same-day intake.** Read the team alert channel directly, plus relevant `@on-call` mentions and handoffs in the team operations and engineering channels. Include bot posts and thread replies. Keep unfiled reports. Use the last successful source checkpoint with a 24-hour overlap. Start a new thread with the last 72 hours plus any earlier shift carryover. Revisit open threads and look for new replies to older posts.
3. **Read Linear two ways.** Start with `linear issues list --view 'On-call Issues' --all --no-cache --output json` when the CLI is available. Use `linear views get 'On-call Issues'` to confirm the filters. The saved view is scoped to unassigned items and items assigned to the authenticated user. Query active EPD issues with the On-call label and its children across all assignees. Fetch tickets linked from Slack or the last digest even if the view excludes them. Refresh state, owner, due date, and comments before proposing changes. Use available connectors for equivalent reads when CLI access is missing.
4. **Correlate and investigate changes.** Join by Linear issue ID, Slack thread, Wiz finding ID, or Datadog monitor ID plus alert group and environment. Reuse existing tickets, automation output, and open PRs. Keep unmatched signals and label uncertain matches. Check runbooks, recent deployments, and scoped Datadog or Sentry evidence for the highest-impact items. For Wiz, use source status and authorized configuration evidence. A resolved scan with an unchanged condition needs an owner decision. Use configuration and telemetry for assessment. Route UAT to the project owner and unclear ownership or priority to the relevant domain owner in the work directory.
5. **Decide and advance.** For each actionable item, give the next concrete step and an owner or proposed owner. Research during the pass and draft the next Slack reply, Linear update, or a bounded investigation brief when useful. If asked to fix an identified issue, check existing work, use the normal isolated repo workflow, and verify the original failure before proposing closure. Perform Slack sends, Linear writes, assignments, and delegation only within the user's authorization. Refresh the source before applying an approved action and record its result to avoid doing it again.

## Respond to a page or incident

Flag a possible P0/P1 or an overdue incident update as soon as you find it. Give the on-call engineer the evidence, incident link, owner, and next deadline. The human responder acknowledges PagerDuty, declares and closes incidents, and applies production changes.

- Primary owns the same-day queue. Secondary supports primary and owns escalated pages until explicitly handed back. Follow the linked monitor and runbook, and verify recovery before resolution. Escalate unclear alerts or missing or ineffective runbooks via the incident workflow.
- Use the current SDLC severity, acknowledgement, declaration, and escalation rules. Use the existing incident room and Incident Manager when present. Track the next update deadline, verification, Linear resolution, and post-mortem. Route external updates through the designated communications owner.

## Keep the thread current

Return a short digest ordered by urgent incidents, new or changed work, then carryover. Include impact, priority, evidence link, owner, and next action. Note actions completed or awaiting approval. Report source coverage explicitly, including missing access, stale results, and incomplete pagination. If a source is incomplete, retain its previous checkpoint and keep its open items in the digest.

End each pass with a compact checkpoint in the thread. Record the pass start time, last successfully covered time per source, open issue IDs, Slack channel and parent-thread timestamps for open reports, active incident deadlines, and completed or declined actions. On the next pass, fetch replies to those open threads regardless of the parent post's age. Revisit a declined action only if material evidence changes or the user asks. Advance a source checkpoint no later than the pass start time so changes during the pass are covered again.

For a handoff, summarize active incidents, open work, noisy alerts, deployments or maintenance to watch, and runbook gaps with links. Draft missing-runbook follow-ups for the project specified by the current SDLC guide.
