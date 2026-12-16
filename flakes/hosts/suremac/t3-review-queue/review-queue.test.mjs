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
const makeQueue = new Function("createHash", "execFileAsync", "existsSync", "readFileSync", "skipFile", "TERMINAL_CHECK_STATES", "EXPECTED_GH_LOGIN", "GH_BIN",
  core + "\nreturn { scan, recordCompleted, drawAstra };");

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
  const file = { contents: JSON.stringify([url(99)]) };
  const api = async (_, args) => {
    const target = args.find(a => a.startsWith("url="))?.slice(4);
    const data = { viewer: { login: "me" }, search: feed(...requested), resource: direct.get(target) };
    return { stdout: JSON.stringify({ data }) };
  };
  return { requested, direct, file, ...makeQueue(createHash, api, () => true, () => file.contents, "skip.json", new Set(["SUCCESS","FAILURE","ERROR"]), "me", "gh") };
}
const done = (p, outcome = "held") => ({ url: p.url, reviewedHead: p.headSha, outcome, concerns: "retry race" });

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
