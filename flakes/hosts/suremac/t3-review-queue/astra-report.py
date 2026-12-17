#!/usr/bin/env python3
"""Read the review queue's private Astra trial results from the local T3 journal."""
import json
import sqlite3
from datetime import datetime
from pathlib import Path
from statistics import median

QUERY = """
SELECT c.result_json, r.input_json, coalesce(nullif(r.result_json, 'null'), a.result_json), a.started_at, a.ended_at
FROM workflow_runs r
JOIN workflow_steps a ON a.run_id=r.run_id AND a.name='review'
LEFT JOIN workflow_steps c ON c.run_id=r.run_id AND c.name='check-queue'
WHERE (r.workflow='review-queue' AND c.status='completed'
        AND (json_type(r.result_json,'$.trialAssignments')='array' OR instr(c.result_json,'astraDraw')>0))
   OR r.workflow='review-queue-pr'
ORDER BY r.started_at
"""


def summarize(passes):
    groups = {True: [], False: []}
    seen = set()
    candidates = {True: set(), False: set()}
    missing = excluded = required = truncated = 0
    for check, run_input, result, start, end in passes:
        # Completed runs retain full results. An open decision may only have a clipped preview.
        result = json.loads(result or "null") or {}
        if isinstance(result, str):
            truncated += 1
            continue
        batch = result.get("trialAssignments")
        if batch is None and check is not None:
            parsed_check = json.loads(check)
            if isinstance(parsed_check, str):
                truncated += 1
                continue
            batch = parsed_check.get("changed", [])
        if batch is None and run_input is not None:
            parsed_input = json.loads(run_input)
            pr = parsed_input.get("pr") if isinstance(parsed_input, dict) else None
            if isinstance(pr, dict) and "url" in pr and "astraDraw" in pr:
                batch = [pr]
        if batch is None:
            truncated += 1
            continue
        rows = result.get("astraTrial", [])
        for pr in batch:
            url = pr["url"]
            matches = [row for row in rows if row["url"] == url]
            if len(matches) != 1:
                missing += 1
                continue
            row = matches[0]
            if not pr["isDraft"]:
                candidates[pr["astraDraw"]].add(url)
            if row["eligibility"] == "excluded" or pr["isDraft"]:
                excluded += 1
                continue
            if url in seen:
                continue
            seen.add(url)
            if row["eligibility"] == "required":
                required += 1
                continue
            if len(batch) == 1 and start and end:
                row["minutes"] = (datetime.fromisoformat(end) - datetime.fromisoformat(start)).total_seconds()/60
            groups[pr["astraDraw"]].append(row)

    print("Astra trial · first eligible reviews · grouped by original assignment")
    if truncated:
        print(f"Clipped previews omitted until the full run result is available: {truncated}")
    if not any(groups.values()) and not (required or excluded or missing or truncated):
        print("No live trial reviews recorded yet.")
        return
    print(f"Outside trial: {required} required PRs, {excluded} excluded reviews. Missing, duplicate or unfinished rows: {missing}.")
    for draw, rows in groups.items():
        completed = [r for r in rows if r["seat"] == "completed"]
        minutes = [r["minutes"] for r in rows if "minutes" in r]
        timing = f"{median(minutes):.1f} min (n={len(minutes)})" if minutes else "n/a"
        print("\n" + ("Extra Astra" if draw else "Usual panel") + f" · {len(rows)} PR{'s' if len(rows)!=1 else ''} · {len(completed)} with Astra")
        print(f"  Eligible among distinct non-drafts: {len(rows)}/{len(candidates[draw])}" if candidates[draw] else "  No non-draft PRs yet")
        if not rows:
            continue
        print(f"  Median review time, single-PR runs only: {timing}")
        count = sum(r["verifiedCount"] for r in rows)
        print(f"  Verified findings across panel: {count} ({count/len(rows):.2f} per PR)")
        if draw:
            print("  Optional Astra seats:", ", ".join(
                f"{sum(r['seat'] == status for r in rows)} {label}"
                for status, label in [("completed", "completed"), ("timeout", "timed out"), ("unavailable", "unavailable"), ("off", "not launched")]
            ))
        if completed:
            hits = sum(bool(r["astraOnly"]) for r in completed)
            print(f"  Completed Astra reviews with a unique finding: {hits}/{len(completed)}")
        print("  Outcomes:", ", ".join(f"{sum(r['outcome']==o for r in rows)} {o}" for o in ("approved","held","skipped")))
        print("  Astra-only findings:", sum(len(r["astraOnly"]) for r in completed),
              "· Verdicts changed:", sum(r["changedVerdict"] for r in completed))
        for r in rows:
            if (draw and r["seat"]!="completed") or (not draw and r["seat"]!="off"):
                print("  Missed trial review:" if draw else "  Unexpected Astra review:", r["url"], r["seat"])
            if r["seat"]=="completed" and (r["astraOnly"] or r["changedVerdict"]):
                print(" ", r["url"], "(changed verdict)" if r["changedVerdict"] else "")
                for item in r["astraOnly"]:
                    print("    -", item)


if __name__ == "__main__":
    db = Path.home()/".t3/userdata/statev2.sqlite"
    with sqlite3.connect(db.as_uri()+"?mode=ro", uri=True) as conn:
        summarize(conn.execute(QUERY))
