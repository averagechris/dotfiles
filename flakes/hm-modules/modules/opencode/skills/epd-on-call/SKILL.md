---
name: epd-on-call
description: Run the EPD on-call triage loop. Check Sentry, Datadog, Slack alerts, and Linear, then investigate, fix, or route actionable work. Use for a first pass, a repeat pass, or an on-call handoff.
---

# EPD on-call

Start with live intake. In the same thread, "run another pass" resumes from the last checkpoint. Run one pass by default. Use a watch window, cadence, or unattended schedule when the user requests it.

EPD triages the team alert queue the same day. Primary owns the queue and secondary helps clear it. Route UAT issues to the project owner and production issues to the owning team or domain expert. Flag possible P0/P1 impact promptly and work through the existing incident thread and incident lead when present.

## Collect and correlate

Read the sources in parallel when possible. Use the authenticated work workspace. Reuse service, project, and channel scope from the thread. Use the last successful checkpoint per source with an overlap for late arrivals. On a first pass, start with the last 72 hours and known carryover. Keep output bounded and report incomplete access, scope, and pagination.

- **Slack.** Read `#al-epd` and `#al-incidents` directly, and check relevant `@on-call` mentions in `#op-epd` and `#gl-eng`. Include bot alerts and replies. Reopen threads linked to unresolved items regardless of the original post's age. Keep actionable posts without tickets.
- **Sentry.** Look for new, regressed, and rising unresolved production errors in the relevant projects. Start with the authenticated organization's production projects or the services established in the thread. Use `sentry issue list --help` for filtering and pagination or the connected Sentry tool. Check representative events, affected users, environment, release, first and last seen, and whether the issue is still occurring. Distinguish a large historical total from current impact.
- **Datadog.** Start with `pup`. Check active production monitors and the monitors linked from alerts. Use scoped logs, metrics, traces, or synthetics to confirm impact, distinguish recovery from silence, and tie changes to deployments. Check the relevant alert group and environment before deciding a monitor has recovered.
- **Linear.** Read `linear issues list --view 'On-call Issues' --all --no-cache --output json` when the CLI is available. The saved view shows unassigned items and items assigned to the authenticated user. Also query active EPD issues with the On-call label and its children across all assignees. Refresh linked tickets directly by ID even when the view excludes them. If a connector result is stale, use an uncached CLI read when available. Check comments, owner, state, and related work before proposing a change.

Group alerts by existing Linear issue, Slack thread, Sentry issue, or Datadog monitor plus environment and alert group. Treat approximate matches as leads. Reuse existing tickets and PRs, and keep unmatched signals visible. Check the live source before treating a Wiz finding or any reported recovery as resolved.

## Work the queue

- **Take the first pass yourself.** Flag a possible P0/P1 as soon as you see it. Start with the most urgent item. Establish what failed, when, and who is affected. Run the smallest primary-source check that could change the next action, such as matching an alert group to a workload result or a deploy. Handle routine evidence checks yourself, then make any authorized status update or bounded fix. Use configuration, audit logs, and telemetry for defensive security triage.
- **Route when the next step needs someone else.** Identify the available owner, the evidence they need, and the condition that completes the work. Check whether the required access is available before requesting it. Use StrongDM for scoped access when authorized and available. If access is blocked, finish the checks you can and route the specific remaining read or decision. Check working hours before routine pings.
- **Track who is handling it.** When authorized, post the current owner and next action in the original Slack thread or existing Linear issue. Refresh the target first and update it when ownership, evidence, or disposition changes. With authorization, file a ticket for actionable work without one. The on-call engineer owns incident declarations and production changes.
- **Delegate when it helps the investigation.** Honor explicit requests. For authorized delegation, give the investigator one question, the scope of allowed actions, and the evidence that would settle it. Use a separate investigation when parallel capacity or expertise materially advances the work. Check for duplicate work first. Keep ownership with the on-call primary and verify the result in the on-call thread. Handle a short query, rollout check, or owner handoff directly by default.
- **Review consequential decisions and fixes.** When asked for a panel, or when making a consequential plan or finalizing substantial work, use `advisor-council`. Give reviewers the evidence and the specific change or decision to challenge, such as a production replay, access-control change, or risky rollout. Keep incident escalation moving during review.
- **Verify before closing.** For an authorized fix with a supported cause, follow the repo's worktree workflow and recheck the original failure through its normal entry point. When rollout is required, confirm the deployed revision and exercise the affected path. For a transient alert, check the affected monitor group and positive evidence of workload recovery, such as a successful run or user flow. State what recovered, what remains unverified, and what would reopen the issue. Carry forward any unresolved prevention work.

## Checkpoint

Report urgent items first, then changed work, completed actions, and outstanding decisions. Each item needs evidence, an owner or proposed owner, and a concrete next step. Record coverage and the last successful time per source. Keep the previous checkpoint for incomplete reads. Advance successful checkpoints no later than the pass start time.

Carry forward unresolved Linear and Sentry IDs, monitor groups, Slack parent-thread links, and active investigation links. Record completed and declined actions so the next pass can focus on changes. Revisit declined actions when material evidence changes or the user asks. For a handoff, summarize open work, recurring alerts, deployments to watch, and runbook gaps.

## On-call references

Use these when the user asks about the process or an item needs a runbook. The routine pass uses the workflow above.

- **SDLC** has the canonical incident response and primary and secondary on-call guides. Follow the monitor's runbook for alert-specific steps. To locate the guides, search `#gl-eng` for `"on-call guide"`.
- **Slack** carries queue expectations and escalation discussion. Search `#gl-eng` for `"on-call issues"` and `#op-epd` for `"weekly update"` when the roster or handoff is relevant.
- **Notion** has the older Primary on-call Guide and Secondary on-call Guide, plus Engineering Guild notes under On-call / Incident Response. Use SDLC for current policy when versions differ.
