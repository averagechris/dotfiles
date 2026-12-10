# Council scorecards

Use this rubric when scoring PRs in `review-queue` or when the user requests a full scorecard. Routine PRs need only a compact verdict and score line in the recap; reserve the full 4-rating breakdown and per-seat explanations for architect holds, material dissent, or explicit requests.

Give each seat the same pinned PR revision and evidence. Reviewers score independently before seeing other verdicts. Leave missing ratings blank and record why (unavailable seat or missing source access).

## Anchors (0 to 100)

- **90 to 100:** Ship as-is. Any note is optional polish.
- **75 to 89:** Ship after named fixes, or ship as-is with minor non-blocking notes. Any score below 90 must cite a concrete finding.
- **Below 75:** Wrong approach, serious reachable defect, or disproportionate complexity.

| Rating | What to judge |
| --- | --- |
| Completeness | Does the change satisfy the agreed scope and cover affected callers? |
| Correctness | Does it produce the intended behavior on reachable paths and handle valuable failure modes without speculative bloat? |
| Simplicity | Is the implementation as small, clean, and maintainable as the problem allows, with defensive code carrying its weight? |
| Should merge | How strongly does this advisor recommend merging the reviewed revision? |

**Using scores:** Scores are visibility and trend signal (report per-seat scores, median, and round-over-round delta when multiple rounds exist), never an automatic veto. Mark rows for a moved head SHA as stale and exclude them from the current verdict. Keep private report content in the session or a local Markdown table; build an HTML scorecard only when explicitly requested.
