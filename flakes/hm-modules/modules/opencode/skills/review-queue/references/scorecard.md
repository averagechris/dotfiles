# Council scorecards

Use the full applicable roster in `advisor-council` for full scorecards. The same rubric applies to routine reviewers so scores stay visible for trend and human scanning without calling the full roster. Give each seat the same pinned PR revision and relevant evidence. Reviewers score independently before seeing anyone else's verdict. A permitted reviewer who lacks source access may identify questions. Record the evidence gap and leave their ratings blank.

Ask each advisor for these four ratings per PR on a 0 to 100 scale, plus a categorical verdict (`Ship`, `Ship with notes`, or `Hold`), each with an explanation of at most one paragraph and code or check references where they support the reason.

Use shared anchors so models grade closer to the same meaning:
- **90 to 100:** Ship as-is. Any note is optional polish.
- **75 to 89:** Ship after the named fixes, or ship as-is with minor non-blocking notes. Any score below 90 must cite a concrete finding.
- **Below 75:** Wrong approach, serious reachable defect, or disproportionate complexity.

| Rating | What to judge |
| --- | --- |
| Completeness | Does the change satisfy the agreed scope and cover affected callers? |
| Correctness | Does it produce the intended behavior on reachable paths and handle valuable failure modes without speculative bloat? |
| Simplicity | Is the implementation as small, clean, and maintainable as the problem allows, with defensive code carrying its weight? |
| Should merge | How strongly does this advisor recommend merging the reviewed revision? Name any verified condition that could change the recommendation. |

**How to use scores:** Scores are for visibility, comparison, and round-over-round trend (report per-seat scores, median, and delta across rounds when multiple rounds exist). **Never treat a raw numeric score as an automatic veto.** Different models grade on different curves. Take a lower score with a grain of salt when it is not backed by a parent-verified, proportional `Defect` or `Complexity` blocker, and never run extra rounds solely to chase a higher number once verified blockers are zero.

Keep one row per PR and advisor, with the PR linked and the reviewed revision visible. Use the advisor's own numbers and reasons. Leave missing ratings blank and show why, including pending or unavailable seats. Mark rows for a changed revision as stale and exclude them from the current verdict. Call out disagreements, dismissed holds, and any verified blocker in the recap.

In T3 Code, use `html_preview` then `html_render` for an inline scorecard. Elsewhere, provide a self-contained local HTML scorecard with a compact Markdown summary. A score button or link opens only that score's paragraph. Include accessible labels that name the advisor, rating, and value. Escape PR and advisor text as data, validate links, and load assets locally or inline. If interactive HTML is unavailable, use a Markdown table with links to the corresponding short reasons or list the reasons below each row. Keep private report content in the current session or local artifact.
