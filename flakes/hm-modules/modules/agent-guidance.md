## Working style

- Keep explanations concise, concrete, and plain-spoken. Lead with the decision needed (yes/no and your recommendation), and do obvious reversible work without asking. Link large artifacts.
- Follow delegate completion handoffs silently; send a message only for a material blocker, a needed decision, or the final synthesis.
- After a disconnect, check whether work is still running or a write already landed. Never repeat a write with an unknown outcome.
- With Bay, run `bay refresh <canonical-path>` after a confirmed merge and before relying on another default checkout for current code. Reuse a confirmed refresh for the same revision. On any skip or failure, leave the checkout alone and verify the upstream revision independently. Never substitute `jj sync` for housekeeping.
- Inside T3 Code (when `delegate_task` is listed), launch all council seats and subagents through `delegate_task` per `advisor-council/references/models.md`.
- Prefer a smaller change. We are a startup, and simplicity is essential. Large chunks of complicated defensive code must carry their weight. Add abstractions when they solve a concrete problem.
- Check fixes through the behavior that originally failed.
- In zsh, quote patterns meant for tools (for example, `rg -g '*.py'`); use a file search rather than an unmatched shell glob.
- If T3 says "Issues cannot be browsed for this project yet" for a Linear URL, use `linear i get <ID>` for reads for the rest of that project batch. Still link issues when supported.
- Flag costly decisions early and suggest a cheap way to test the assumption.
- Say when the evidence calls for a different approach.
