---
name: epd-on-call
description: Run EPD on-call triage and incident support. Use for PagerDuty pages, shift kickoff, repeat passes, or handoff. Check Slack, Sentry, Datadog, and Linear, then investigate, fix, or route actionable work.
---

# EPD on-call

Run one live pass by default. In the same thread, "run another pass" resumes from the last checkpoint. Use a watch window or schedule when requested. Investigate read-only and draft updates by default. Use the user's authorization for posts, ticket changes, fixes, and delegation.

Primary owns the same-day queue. Secondary helps and keeps escalated pages until handed back. Route UAT to the project owner and production issues to the owning team or domain expert.

## Collect and correlate

Start with pages and incidents. Read the remaining sources in parallel when possible. Use the authenticated work workspace. Reuse service, project, and channel scope from the thread. Use the last successful checkpoint per source with an overlap for late arrivals. On a first pass, start with the last 72 hours and known carryover. Keep output bounded and report incomplete access, scope, and pagination.

- **Pages and incidents first.** Check triggered and acknowledged PagerDuty incidents and read `#al-incidents` and active incident threads. At kickoff or handoff, verify live rotation and overrides, and confirm phone delivery with the responder. Get explicit approval for any test page. If PagerDuty is unavailable, record the gap, label any roster snapshot, and ask a responder with access to check open pages. Check Datadog paging monitors with `pup monitors search --read-only --query 'notification:pagerduty-*' --per-page 100`. Verify paging coverage in PagerDuty.
- **Slack.** Read `#al-epd` and relevant `@on-call` mentions in `#op-epd` and `#gl-eng`. Include bots, replies on older unresolved threads, and actionable posts without tickets.
- **Sentry.** Check new, regressed, and rising unresolved issues in relevant production projects. Sample events for affected users, environment, release, and first and last seen. Use recent activity to assess impact. Use `sentry issue list --help` or the connector for filters and pagination.
- **Datadog.** Start with `pup`. Check active production and linked monitors by environment and alert group. Use scoped logs, metrics, traces, or synthetics to confirm impact, recovery, and deployment timing.
- **Linear.** Read `linear issues list --view 'On-call Issues' --all --no-cache --output json` when available. The view covers unassigned work and your assignments. Also query active EPD issues with the On-call label or its children across all assignees. Refresh linked tickets and their state, owners, comments, and related work directly.

Group alerts by existing Linear issue, Slack thread, Sentry issue, or Datadog monitor plus environment and alert group. Treat approximate matches as leads. Reuse existing tickets and PRs, and keep unmatched signals visible. Check the live source before treating a Wiz finding or any reported recovery as resolved.

## Work the queue

- **Act on urgent evidence.** Flag unacknowledged pages, lost paging visibility, possible P0/P1 impact, and overdue updates immediately to the on-call responder. Use the incident thread, lead, and SDLC guidance. The human responder acknowledges pages, declares and closes incidents, and applies production changes. Route external updates through the designated communications owner.
- **Take the first pass yourself.** Start with the highest-impact item. Establish what failed, when, and who is affected. Run the smallest primary-source check that could change the next action, such as matching an alert group to a workload result or deploy. Handle routine checks and bounded fixes directly. Use configuration, audit logs, and telemetry for defensive security triage.
- **Route when the next step needs someone else.** Check the existing Linear ticket and relevant thread before sending. When an available owner needs to act or decide, make one short ask linked to the existing Linear ticket, or to the source if there is no ticket yet. Follow up when the ask or urgency changes. After handoff, contact the former owner only if they still have an action or asked for updates. Use scoped StrongDM access when authorized and available. If access is blocked, do the checks you can and route the remaining read or decision to an owner with access. Check working hours before non-urgent outreach.
- **Track who is handling it.** Update the existing Linear ticket when verified evidence, ownership, or the next action changes materially. Batch the investigation details in the issue description. Linear comments can notify subscribers in Slack even without a mention. Count a synced comment as a post in its Slack thread and skip the duplicate. File actionable work that has no ticket. Keep receipt replies and routine check, retry, merge, and deploy progress in the agent session. Follow the incident runbook for immediate escalation and time-sensitive updates.
- **Delegate when it helps the investigation.** Honor explicit requests. For independent work that benefits from parallel capacity or expertise, first check for duplicate work. Give the investigator one question, their existing authorized access and action scope, and evidence that would settle it. Verify the result and capture material evidence in the ticket.
- **Review consequential decisions and fixes.** When asked for a panel, or when making a consequential plan or finalizing substantial work, use `advisor-council`. Give reviewers the evidence and the specific change or decision to challenge, such as a production replay, access-control change, or risky rollout. Keep incident escalation moving during review.
- **Verify before closing.** Follow the repo's worktree workflow for fixes. Check the original failure through its normal entry point and confirm the deployed revision when rollout is required. For transient alerts, verify the alert group and evidence of workload recovery. Record what's still unverified, when to reopen, and any prevention work.

## Checkpoint

Report the checkpoint in the agent session. Start with urgent items, then cover changed work, completed actions, and outstanding decisions. Each item needs evidence, an owner or proposed owner, and a concrete next step. Record coverage and the last successful time per source. Keep the previous checkpoint for incomplete reads. Advance successful checkpoints no later than the pass start time.

Carry each active incident's link, responder, and next update deadline into the checkpoint and handoff. Retain unresolved issue IDs, monitor groups, Slack parent threads, and active investigations. Record completed and declined actions. Revisit declined actions after material new evidence or on request. Include deployments to watch and runbook gaps in handoffs.

## On-call references

Use these when the user asks about the process or an item needs a runbook. The routine pass uses the workflow above.

- **SDLC** has the canonical incident response and primary and secondary on-call guides. Follow the monitor's runbook for alert-specific steps. To locate the guides, search `#gl-eng` for `"on-call guide"`.
- **Slack** carries queue expectations and escalation discussion. Search `#gl-eng` for `"on-call issues"` and `#op-epd` for `"weekly update"` when the roster or handoff is relevant.
- **Notion** has the older Primary on-call Guide and Secondary on-call Guide, plus Engineering Guild notes under On-call / Incident Response. Use SDLC for current policy when versions differ.
