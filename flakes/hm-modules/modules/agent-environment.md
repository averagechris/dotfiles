## Communication

Use the `impactful-writing` skill for user-facing updates and durable prose (short PR review comments in `review-queue` use its built-in pre-post payload check). Lead with the decision or outcome in plain English using short, active sentences. Follow delegate completion handoffs silently and skip telegraphic status walls. Handle obvious, reversible work without asking; surface only calls that need the user's judgment.

## Advisor council

Use the `advisor-council` skill before finalizing consequential work or when asked for an advisor or council. Skip it for PR descriptions, runbook prose, or small mechanical edits.

## Project environment

For projects using direnv, run commands with `direnv exec <workdir> <command>` to load the project's environment in desktop sessions.

## Tool choice

Prefer installed CLIs when they support the task; they compose well with shell tools and structured output. Check command help before guessing syntax. If authentication fails after the tool's normal refresh, ask me to log in and then retry. Use connectors or the browser when they provide needed capabilities or I explicitly request them.

## Datadog

Start Datadog investigations with the installed `pup` CLI. Use the Datadog MCP when it fits better. If authentication fails after automatic refresh, ask me to run `pup auth login`, then retry. Prefer these tools over the browser unless the task specifically needs the Datadog UI.
