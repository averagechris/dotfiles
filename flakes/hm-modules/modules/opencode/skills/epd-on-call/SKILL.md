---
name: epd-on-call
description: Run EPD on-call triage and incident support. Use for PagerDuty pages, shift kickoff, repeat passes, or handoff. Check Slack, Sentry, Datadog, and Linear, then investigate, fix, or route actionable work.
---

# EPD on-call

Run one live pass by default. In the same thread, "run another pass" resumes from the last checkpoint. Use a watch window or schedule when requested. Investigate read-only by default. Apply the user's authorization for substantive changes. Keep routine progress and drafts in the agent session.

Primary owns the same-day queue. Secondary helps and keeps escalated pages until handed back. Look up the project owner for UAT and the owning team or domain expert for production.

## Coworker outreach

Routine triage generates zero coworker notifications by default. A request to run a pass, investigate, coordinate, or delegate authorizes no outreach. Only the parent agent can send routine outreach after approval. Subagents return evidence and drafts to the parent and have no authority to notify or page anyone. Carry this rule into delegated work and recurring passes. If the user stops outreach, cancel all unsent and queued contact, including in delegated work.

- **Count indirect notifications.** Treat DMs, channel or thread replies, mentions, assignments, subscriptions, comments, and reviewer requests as outreach. Draft new Linear issues in the session by default, even if unassigned. Issue creation, status changes, labels, and synced comments can notify others. Count a synced comment as a post in its Slack thread and skip the duplicate. With authorization, batch material changes to evidence, ownership, or the next action in an existing issue description when the edit is known to be quiet. Check for notifications before opening an on-call fix PR, even as a draft, or marking it ready. Keep authorized fix PRs in draft unless the user approves notifying reviewers. If opening a draft may notify coworkers, get approval first.
- **Finish the work you can.** Check the existing ticket and thread and exhaust the relevant authorized checks, including scoped StrongDM access when available. If someone still needs to act, verify current ownership from the team's current service ownership source, ticket handoff, or live rotation. Separately verify the exact recipient's active membership in the intended workspace or organization through a current account lookup. Old threads, cached directory matches, profile cards without account status, and message links don't establish either check. If ownership or activity is unknown, ambiguous, or stale, or the account is inactive, keep the ask in the session. Leave former employees out of routine handoffs. If you can verify the owning team's intake route, propose it for approval. Get fresh approval for any replacement recipient or channel.
- **Ask the user before sending.** Explain what you tried, what you cannot do, and why this person or team is needed. Show the verified destination and one short draft with the action and a link to the existing Linear ticket, or the source when there is no ticket. Approval covers that specific send. A direct request to contact a specific destination for a specific action also counts. Check ownership when routing work and verify account status even for explicitly named recipients. Immediately before sending, recheck the ticket, thread, need, applicable ownership, and account status. Check working hours for non-urgent outreach. Keep follow-ups in the session until separately approved. A material change to the ask, evidence, or destination, or the end of the pass, expires approval. If the ask is already answered, cancel it. If a send is ambiguous, check the destination before doing anything else and do not retry automatically.

Follow the existing authorized incident runbook for immediate escalation and time-sensitive updates without waiting for routine outreach approval. Use its designated pager, responder, or incident thread and its documented fallback. Urgency does not authorize an ad hoc DM. Separately requested PR reviews keep their existing comment and approval rules.

## Collect and correlate

Start with pages and incidents. Read the remaining sources in parallel when possible. Use the authenticated work workspace. Reuse service, project, and channel scope from the thread. Use the last successful checkpoint per source with an overlap for late arrivals. On a first pass, start with the last 72 hours and known carryover. Keep output bounded and report incomplete access, scope, and pagination.

- **Pages and incidents first.** Check triggered and acknowledged PagerDuty incidents and read `#al-incidents` and active incident threads. At kickoff or handoff, verify live rotation and overrides, and check evidence of phone delivery. Draft any confirmation ask under the outreach rule. Get explicit approval for any test page. If PagerDuty is unavailable, record the gap, label any roster snapshot, and use the documented fallback. If no fallback is available, flag it to the user immediately and draft any request for a responder to check open pages. Check Datadog paging monitors with `pup monitors search --read-only --query 'notification:pagerduty-*' --per-page 100`. Verify paging coverage in PagerDuty.
- **Slack.** Read `#al-epd` and relevant `@on-call` mentions in `#op-epd` and `#gl-eng`. Include bots, replies on older unresolved threads, and actionable posts without tickets.
- **Sentry.** Check new, regressed, and rising unresolved issues in relevant production projects. Sample events for affected users, environment, release, and first and last seen. Use recent activity to assess impact. Use `sentry issue list --help` or the connector for filters and pagination.
- **Datadog.** Start with `pup`. Check active production and linked monitors by environment and alert group. Use scoped logs, metrics, traces, or synthetics to confirm impact, recovery, and deployment timing.
- **Linear.** Read `linear issues list --view 'On-call Issues' --all --no-cache --output json` when available. The view covers unassigned work and your assignments. Also query active EPD issues with the On-call label or its children across all assignees. Refresh linked tickets and their state, owners, comments, and related work directly.

Group alerts by existing Linear issue, Slack thread, Sentry issue, or Datadog monitor plus environment and alert group. Treat approximate matches as leads. Reuse existing tickets and PRs, and keep unmatched signals visible. Check the live source before treating a Wiz finding or any reported recovery as resolved.

## Work the queue

- **Act on urgent evidence.** Flag unacknowledged pages, lost paging visibility, possible P0/P1 impact, and overdue updates immediately using the authorized runbook route. If the user is the responder or that route is unavailable, flag it in the session immediately. The human responder acknowledges pages, declares and closes incidents, and applies production changes. Route external updates through the designated communications owner.
- **Take the first pass yourself.** Start with the highest-impact item. Establish what failed, when, and who is affected. Run the smallest primary-source check that could change the next action, such as matching an alert group to a workload result or deploy. Handle routine checks and bounded fixes directly. Use configuration, audit logs, and telemetry for defensive security triage.
- **Delegate agent investigations when it helps.** Honor explicit requests. For independent work that benefits from parallel capacity or expertise, first check for duplicate work. Give the subagent one question, authorized investigation scope, and evidence that would settle it. Require findings in the parent session and verify the result.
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
