// node --test review-queue.test.mjs (Node 24). Run the workflow's intake and
// checkpoint code with synthetic GitHub responses, without loading T3 or writing reviews.
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { stripTypeScriptTypes } from "node:module";
import test from "node:test";

const source = stripTypeScriptTypes(readFileSync(new URL("./review-queue.ts", import.meta.url), "utf8"));
const core = source.slice(source.indexOf("const drawAstra"), source.indexOf("const Hold")) +
  source.slice(source.indexOf("const fields ="), source.indexOf("const isChicagoWeekday"));
const makeQueue = new Function("createHash", "execFileAsync", "existsSync", "readFileSync", "skipFile", "teamsFile", "TERMINAL_CHECK_STATES", "EXPECTED_GH_LOGIN", "GH_BIN", "T3_BIN", "PROJECT_PATH", "MAX_ATTEMPTS_PER_FINGERPRINT", "MAX_SIBLING_CONTEXT",
  core + "\nreturn { scan, scanSinglePr, reconcileTracked, activePrUrlsFromRuns, nextDispatchKey, recordCompleted, drawAstra, isDecisionThreadId, formatDecisionTitle, openDecisionThread };");

const url = n => "https://github.com/example/app/pull/" + n;
const feed = (...nodes) => ({ nodes });
function pr(number = 1) {
  return {
    url: url(number), number, title: "Change", body: "", state: "OPEN", isDraft: false,
    baseRefName: "main", headRefOid: "a".repeat(40), repository: { nameWithOwner: "example/app" },
    comments: feed(), reviews: feed(), reviewThreads: feed(), commits: feed(), pending: { totalCount: 0 }, verdict: feed(),
  };
}
function setup(...requested) {
  const direct = new Map();
  const teamRequested = new Map();
  const file = { contents: JSON.stringify([url(99)]) };
  const teams = { contents: null };
  const calls = [];
  let t3Handler = async () => ({ stdout: JSON.stringify({ threadId: "mcp:19346122-9359-4309-bcb9-862bac3c39cc" }) });
  const api = async (bin, args) => {
    calls.push({ bin, args });
    if (bin === "t3") return t3Handler(args);
    const target = args.find(a => a.startsWith("url="))?.slice(4);
    const searchQuery = args.find(a => a.startsWith("searchQuery="))?.slice(12) ?? "";
    const teamMatch = searchQuery.match(/team-review-requested:(\S+)/);
    const searchNodes = teamMatch ? (teamRequested.get(teamMatch[1]) ?? []) : requested;
    const data = { viewer: { login: "me" }, search: feed(...searchNodes), resource: direct.get(target) };
    return { stdout: JSON.stringify({ data }) };
  };
  const exists = (p) => (p === "teams.json" ? teams.contents !== null : true);
  const read = (p) => (p === "teams.json" ? teams.contents : file.contents);
  return {
    requested,
    teamRequested,
    direct,
    file,
    teams,
    calls,
    setT3Handler(fn) { t3Handler = fn; },
    ...makeQueue(createHash, api, exists, read, "skip.json", "teams.json", new Set(["SUCCESS","FAILURE","ERROR"]), "me", "gh", "t3", "/proj", 3, 20),
  };
}
const done = (p, outcome = "held") => ({ url: p.url, reviewedHead: p.headSha, outcome, concerns: "retry race" });

test("a private hold stays quiet without a GitHub review until discussion changes", async () => {
  const p = pr();
  const q = setup(p);
  const { changed } = await q.scan({});
  const held = q.recordCompleted({}, changed, [{ ...done(changed[0]), concerns: "scope decision" }]);
  const quiet = await q.scan(held);
  assert.equal(quiet.changed.length, 0);
  p.comments = feed({ id: "scope-update", viewerDidAuthor: false });
  const next = await q.scan(quiet.tracked);
  assert.equal(next.changed[0].hold.concerns, "scope decision");
});

test("a held PR disappears from requests, gets a fix and is approved without another request", async () => {
  const p = pr();
  const q = setup(p);
  const { changed } = await q.scan({});
  const held = q.recordCompleted({}, changed, [done(changed[0])]);
  q.requested.pop();
  q.direct.set(p.url, p);
  const mine = { id: "mine", viewerDidAuthor: true };
  p.reviews = feed(mine);
  p.reviewThreads = feed({ id: "thread", comments: feed(mine), isResolved: false });
  assert.equal((await q.scan(held)).changed.length, 0);
  p.headRefOid = "b".repeat(40);
  const next = await q.scan(held);
  assert.equal(next.changed[0].hold.headSha, changed[0].headSha);
  assert.equal(next.changed[0].hold.concerns, "retry race");
  assert.equal(next.changed[0].astraDraw, changed[0].astraDraw);
  const approved = q.recordCompleted(next.tracked, next.changed, [done(next.changed[0], "approved")]);
  assert.deepEqual((await q.scan(approved)).tracked, {});
});

test("a hold survives a missing lookup and a draft, then wakes once on ready", async () => {
  const p = pr();
  const q = setup(p);
  const { changed } = await q.scan({});
  const held = q.recordCompleted({}, changed, [done(changed[0])]);
  q.requested.pop();
  assert.deepEqual((await q.scan(held)).tracked, held);
  q.direct.set(p.url, p);
  p.isDraft = true;
  const paused = await q.scan(held);
  assert.equal(paused.changed.length, 0);
  p.isDraft = false;
  q.requested.push(p);
  const ready = await q.scan(paused.tracked);
  assert.equal(ready.changed.length, 1);
  assert.equal((await q.scan(q.recordCompleted(ready.tracked, ready.changed, [done(ready.changed[0])]))).changed.length, 0);
});

test("only a later current-head approval or a terminal PR ends a hold", async () => {
  const p = pr();
  const q = setup(p);
  const { changed } = await q.scan({});
  const held = q.recordCompleted({}, changed, [done(changed[0])]);
  q.requested.pop();
  q.direct.set(p.url, p);
  const verdict = { state: "APPROVED", submittedAt: "2000-01-01T00:00:00Z", commit: { oid: p.headRefOid } };
  p.verdict = feed(verdict);
  assert.ok((await q.scan(held)).tracked[p.url].hold);
  verdict.submittedAt = "2099-01-01T00:00:00Z";
  verdict.commit.oid = "other";
  assert.ok((await q.scan(held)).tracked[p.url].hold);
  verdict.commit.oid = p.headRefOid;
  assert.deepEqual((await q.scan(held)).tracked, {});
  p.verdict = feed();
  for (p.state of ["CLOSED", "MERGED"]) assert.deepEqual((await q.scan(held)).tracked, {});
});

test("mid-review updates stay queued even when the head has not changed", async () => {
  for (const mutate of [
    p => p.comments = feed({ id: "reply" }),
    p => p.reviews = feed({ id: "bot" }),
    p => p.reviewThreads = feed({ id: "thread", comments: feed({ id: "reply" }) }),
    p => p.commits = feed({ commit: { statusCheckRollup: { state: "SUCCESS" } } }),
    p => p.baseRefName = "release",
    p => p.body = "changed",
    p => p.headRefOid = "new",
  ]) {
    const p = pr();
    const q = setup(p);
    const { changed } = await q.scan({});
    mutate(p);
    const held = q.recordCompleted({}, changed, [done(changed[0])]);
    assert.equal((await q.scan(held)).changed.length, 1);
  }
});

test("a partial batch retries missing, skipped, duplicate and wrong-head results", async () => {
  const q = setup(...[1,2,3,4,5,99].map(pr));
  const { changed } = await q.scan({});
  const [a,b,c,d] = changed;
  const next = q.recordCompleted({}, changed, [done(a), done(b,"skipped"), done(c), done(c), {...done(d), reviewedHead:"other"}]);
  assert.deepEqual(Object.keys(next), [a.url]);
  assert.deepEqual((await q.scan(next)).changed.map(p => p.number), [2,3,4,5]);
});

test("pending human reviews pause intake and an approved head stays quiet", async () => {
  const p = pr();
  const q = setup(p);
  p.pending.totalCount = 1;
  assert.equal((await q.scan({})).changed.length, 0);
  p.pending.totalCount = 0;
  const { changed } = await q.scan({});
  const held = q.recordCompleted({}, changed, [done(changed[0])]);
  p.pending.totalCount = 1;
  p.headRefOid = "b".repeat(40);
  const paused = await q.scan(held);
  assert.equal(paused.changed.length, 0);
  p.pending.totalCount = 0;
  assert.equal((await q.scan(paused.tracked)).changed.length, 1);
  p.verdict = feed({state: "APPROVED", commit: {oid: p.headRefOid}});
  assert.equal((await q.scan({})).changed.length, 0);
  p.headRefOid = "c".repeat(40);
  assert.equal((await q.scan({})).changed.length, 1);
});

test("a hold on a newer commit stays tracked without acknowledging unseen activity", async () => {
  const p = pr();
  const q = setup(p);
  const { changed } = await q.scan({});
  p.headRefOid = "b".repeat(40);
  q.requested.pop();
  q.direct.set(p.url, p);
  const newer = { ...done(changed[0]), reviewedHead: p.headRefOid };
  const held = q.recordCompleted({}, changed, [newer]);
  const next = await q.scan(held);
  assert.equal(next.changed.length, 1);
  assert.equal(next.changed[0].hold.headSha, p.headRefOid);
  assert.equal(next.changed[0].hold.concerns, newer.concerns);
  const saved = q.recordCompleted(next.tracked, next.changed, [newer]);
  assert.equal((await q.scan(saved)).changed.length, 0);
  assert.deepEqual(q.recordCompleted({}, changed, [{ ...newer, outcome: "approved" }]), {});
});

test("each scan reads the current exclusions and refuses malformed lists", async () => {
  const p = pr();
  const q = setup(p);
  assert.equal((await q.scan({})).changed.length, 1);
  q.file.contents = JSON.stringify([p.url]);
  assert.equal((await q.scan({})).changed.length, 0);
  for (const value of [p.url, null, {}, [123], ["bad URL"]]) {
    q.file.contents = JSON.stringify(value);
    await assert.rejects(q.scan({}), /skip.json/);
  }
  q.file.contents = "[]";
  assert.equal((await q.scan({})).changed.length, 1);
});

test("reconcileTracked preserves concurrent worker commits and active PR holds while pruning settled PRs", async () => {
  const q = setup();
  const u1 = url(1), u2 = url(2), u3 = url(3), u4 = url(4);
  const oldHold = { headSha: "a".repeat(40), since: "2026-12-16T00:00:00Z", concerns: "old" };
  const newHold = { headSha: "b".repeat(40), since: "2026-12-16T01:00:00Z", concerns: "new" };
  const previous = {
    [u1]: { fingerprint: "f1", hold: oldHold }, // merged during scan -> should be pruned
    [u2]: { fingerprint: "f2", hold: oldHold }, // worker still active -> must not be pruned
    [u3]: { fingerprint: "f3", hold: oldHold }, // worker updated mid-scan -> must keep new entry
  };
  const current = {
    [u1]: { fingerprint: "f1", hold: oldHold },
    [u2]: { fingerprint: "f2", hold: oldHold },
    [u3]: { fingerprint: "f3-new", hold: newHold },
    [u4]: { fingerprint: "f4" }, // brand-new worker commit mid-scan -> must stay
  };
  const scannedTracked = {}; // scan saw u1/u2/u3 gone
  const next = q.reconcileTracked(current, previous, scannedTracked, new Set([u2]));
  assert.deepEqual(next, {
    [u2]: { fingerprint: "f2", hold: oldHold },
    [u3]: { fingerprint: "f3-new", hold: newHold },
    [u4]: { fingerprint: "f4" },
  });
});

test("activePrUrlsFromRuns treats running, paused, and non-decision waiting runs as in-flight", () => {
  const q = setup();
  const active = q.activePrUrlsFromRuns([
    { status: "running", detail: null, key: `${url(1)}#abc#0`, subject: { url: url(1) } },
    { status: "waiting", detail: "queue review-queue-pr", key: `${url(2)}#def#0`, subject: { url: url(2) } },
    { status: "waiting", detail: "agent review", key: `${url(3)}#ghi#0`, subject: null },
    { status: "paused", detail: "review", key: `${url(4)}#jkl#0`, subject: { url: url(4) } },
    { status: "waiting", detail: "review-decision", key: `${url(5)}#mno#0`, subject: { url: url(5) } },
    { status: "completed", detail: null, key: `${url(6)}#pqr#0`, subject: { url: url(6) } },
    { status: "stopped", detail: "review failed", key: `${url(7)}#stu#0`, subject: { url: url(7) } },
  ]);
  assert.deepEqual([...active].sort(), [url(1), url(2), url(3), url(4)].sort());
});

test("scanSinglePr validates URL and enforces open, non-draft, non-pending eligibility", async () => {
  const p = pr(7);
  const q = setup();
  q.direct.set(p.url, p);
  await assert.rejects(q.scanSinglePr("not-a-url", {}), /Invalid GitHub PR URL/);
  const ok = await q.scanSinglePr(p.url, { [p.url]: { fingerprint: "old", hold: { headSha: "a".repeat(40), since: "2026-12-16T00:00:00Z", concerns: "keep" } } });
  assert.equal(ok.skipReason, null);
  assert.equal(ok.pr.url, p.url);
  assert.equal(ok.pr.hold.concerns, "keep");
  p.isDraft = true;
  assert.equal((await q.scanSinglePr(p.url, {})).skipReason, "PR is a draft");
  p.isDraft = false;
  p.pending.totalCount = 1;
  assert.equal((await q.scanSinglePr(p.url, {})).skipReason, "unpublished pending review exists");
  p.pending.totalCount = 0;
  p.state = "MERGED";
  assert.equal((await q.scanSinglePr(p.url, {})).skipReason, "PR is merged");
});

test("nextDispatchKey gives each retry attempt a distinct key and stops at the attempt cap", () => {
  const q = setup();
  const item = { url: url(2), fingerprint: "2".repeat(64) };
  const keys = [0, 1, 2, 3, 4].map(attempt => q.nextDispatchKey(item, attempt));
  assert.equal(keys.slice(0, 3).every(Boolean), true);
  assert.equal(new Set(keys.slice(0, 3)).size, 3);
  assert.deepEqual(keys.slice(3), [null, null]);
});

test("decision thread ID validation accepts T3 workflow and top-level IDs and rejects unsafe strings", () => {
  const q = setup();
  for (const id of [
    `workflow:${"a".repeat(64)}`,
    `mcp:launch:${"f".repeat(64)}`,
    "mcp:19346122-9359-4309-bcb9-862bac3c39cc",
    "19346122-9359-4309-bcb9-862bac3c39cc",
  ]) {
    assert.equal(q.isDecisionThreadId(id), true);
  }
  for (const bad of ["", "workflow:short", "../other", "mcp:19346122/foo", "https://example.com", null, 42]) {
    assert.equal(q.isDecisionThreadId(bad), false);
  }
});

test("openDecisionThread launches a listed top-level thread and falls back cleanly on errors", async () => {
  const q = setup();
  const meta = { url: url(5), repo: "example/app", number: 5, headSha: "b".repeat(40) };
  const items = [{ url: url(5), title: "Decision needed · app #5 · Start\nrollout?", kind: "escalation", summary: "Recommend holding." }];
  const reviewThreadId = `workflow:${"c".repeat(64)}`;

  const launched = await q.openDecisionThread(meta, items, "Full recap here.", reviewThreadId);
  assert.equal(launched, "mcp:19346122-9359-4309-bcb9-862bac3c39cc");
  const call = q.calls.at(-1);
  assert.equal(call.bin, "t3");
  assert.deepEqual(call.args.slice(0, 6), [
    "thread", "start", "--title", "Decision needed · app #5 · Start rollout?", "--json", "/proj",
  ]);
  assert.ok(call.args[6].includes(url(5)));
  assert.ok(call.args[6].includes(reviewThreadId));
  assert.equal(q.formatDecisionTitle(meta, [{ title: "   " }]), "Decision needed · example/app#5");

  q.setT3Handler(async () => ({ stdout: JSON.stringify({ threadId: "../bad" }) }));
  assert.equal(await q.openDecisionThread(meta, items, "Full recap here.", reviewThreadId), null);

  q.setT3Handler(async () => { throw Error("server unavailable"); });
  assert.equal(await q.openDecisionThread(meta, items, "Full recap here.", reviewThreadId), null);
});

test("scan includes opted-in team review requests, deduplicates them, and refuses malformed teams.json", async () => {
  const directPr = pr(1);
  const teamPr = pr(2);
  const q = setup(directPr);
  q.teamRequested.set("example/approvers", [directPr, teamPr]);
  q.teams.contents = JSON.stringify(["example/approvers", "example/approvers"]);

  const res = await q.scan({});
  assert.deepEqual(res.changed.map(p => p.number).sort(), [1, 2]);
  const teamCall = q.calls.find(c => c.args.some(a => a.includes("team-review-requested:example/approvers")));
  assert.ok(teamCall);
  assert.ok(teamCall.args.some(a => a.includes("-author:me")));

  for (const bad of ["example/approvers", null, {}, [123], ["no-slash"], ["org/team with space"]]) {
    q.teams.contents = JSON.stringify(bad);
    await assert.rejects(q.scan({}), /teams.json/);
  }
});
