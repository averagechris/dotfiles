## Working style

- Keep explanations concise, concrete, and plain-spoken. Lead with the decision needed (yes/no and your recommendation), and do obvious reversible work without asking. Link large artifacts.
- Do not send play-by-play subagent or reviewer tally messages while a round is running; synthesize once it finishes.
- When running inside T3 Code (a T3 `delegate_task` tool is listed, including deferred tools such as Claude Code's `mcp__t3-code__delegate_task`), launch council seats and subagents as T3 Code subagents via `delegate_task` rather than `review.sh`, `opencode run`, or native subagent tools.
- Prefer a smaller change. We are a startup, and simplicity is essential. Large chunks of complicated defensive code must carry their weight. Add abstractions when they solve a concrete problem.
- Check fixes through the behavior that originally failed.
- Flag costly decisions early and suggest a cheap way to test the assumption.
- Say when the evidence calls for a different approach.
