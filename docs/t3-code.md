# T3 Code

Home Manager installs the upstream stable T3 Code desktop on `thorny`,
`tater`, `suremac`, and `taro`. The `t3-code-nix` flake packages the official
[T3 Code releases](https://github.com/pingdotgg/t3code/releases) for Apple
Silicon and x86-64 Linux. Open T3 Code from the desktop launcher or run
`t3code`. The desktop app starts its own local backend. The packaged launcher disables
in-app update checks. On macOS, activation sets the same flag for the current
login session.

Home Manager sets `T3CODE_TELEMETRY_ENABLED=false` to disable product analytics
and `T3CODE_OTEL_SDK_DISABLED=true` to disable OpenTelemetry export in the
desktop app and its backend. On macOS, a Home Manager launch agent sets both
flags in the GUI session during activation and at login. Fully quit and
reopen T3 Code after activation or if macOS restored it at login. After a
rollback, sign out to clear the old GUI session values. The Linux desktop
entry passes both flags directly. Use a fresh login shell for terminal
launches. T3 Code dev servers started from that shell inherit the flags too.
Mobile diagnostics and T3 Connect activity publishing have their own controls.

The shared Home Manager module enables the OpenCode provider, sets its binary
path through the active Home Manager profile (`<home.profileDirectory>/bin/opencode`,
which resolves to `/etc/profiles/per-user/chris/bin/opencode` on hosts using
`home-manager.useUserPackages`), and declares baseline environment and client
defaults (each overridable per host with `lib.mkDefault`):

- **Default thread model** (`defaultModelSelection`, when
  `dotfiles.t3code.openrouterApiKeyFile` is set — `suremac` and `tater`):
  `opencode` / `openrouter/~google/gemini-neon-latest` with `variant = "high"`.
  Hosts without a managed OpenRouter key (`taro`, `thorny`) keep model defaults
  UI-owned unless overridden.
- **Text generation model** (`textGenerationModelSelection`, when
  `dotfiles.t3code.openrouterApiKeyFile` is set): defaults to `opencode` /
  `openrouter/~anthropic/claude-haiku-latest` with `variant = "none"` for fast,
  low-cost thread titles, branch names, commit messages, PR copy, and voice
  transcript cleanup (`suremac` overrides this to use `claudeAgent` /
  `claude-haiku-5-5` at `effort = "low"`).
- **Automatic cleanup and settlement** (`storageCleanup`, `sidebarAutoSettle*`):
  keeps threads and worktrees open after PR merge for follow-up work
  (`sidebarAutoSettleOnMerge = false`, `storageCleanup.worktreeOnMerge = false`),
  auto-settles idle threads after 3 days (`sidebarAutoSettleAfterDays = 3`,
  `sidebarAutoSettleKeepPullRequests = false`), and removes worktrees on thread
  deletion, unchanged settled/archived threads, 3 days after settlement, or 14
  days of inactivity while keeping worktrees with `uncommitted-changes`; also
  prunes browser artifacts and rotated logs after 14 days.
- **Source control, workflows, and macOS worktrees**: enables
  `defaultAutoPull` (fast-forwards clean default-branch checkouts from
  upstream), `removeAgentCreditsOnMerge`, durable `workflowsEnabled`
  (`~/.t3/workflows/`), and macOS APFS copy-on-write `fastWorktreeCheckout`.
- **Thread details items** (`clientSettings.threadDetailsItems`): shows
  `usage`, `context`, and `tasks` in the thread details panel.
- **Voice transcription dictionary** (`dotfiles.t3code.speechCustomWords` and
  `dotfiles.t3code.speechCustomWordsFiles`): merges a baseline public list of
  Nix/tooling terms with any host-specific runtime JSON files (on `suremac`,
  the agenix-decrypted `secrets/t3code-speech-words-work.age`) into
  `~/.t3/userdata/client-settings.json` (`speechCustomWords`) during Home
  Manager activation. Secret terms are read at activation time and never
  embedded in the Nix store; when secret files are configured, the merger
  writes `client-settings.json` atomically with mode `0600`. If a configured
  secret file is unreadable during bootstrap, activation logs a warning and
  preserves any existing `speechCustomWords` entries without overwriting them.

## Custom voice dictionary

T3 Code stores personal voice dictionary entries in
`~/.t3/userdata/client-settings.json` under `speechCustomWords`. Each entry has
the shape `{"term": "Agenix", "aliases": ["age nix"]}` (`aliases` optional).
T3 Code enforces a maximum of **100 entries**, **8 aliases per entry**, **50
UTF-16 code units per spelling**, and **global case-insensitive uniqueness**
across every `term` and `alias`.

- `term` biases speech recognition vocabulary and fuzzy phonetic correction.
- `aliases` run exact case-insensitive whole-word replacement on every
  transcript — never use ordinary English words as aliases.

Home Manager owns `speechCustomWords` whenever `dotfiles.t3code.speechCustomWords`
or `dotfiles.t3code.speechCustomWordsFiles` is non-empty, while preserving all
other UI-managed keys in `client-settings.json`. Set
`dotfiles.t3code.speechCustomWords = []` (with no `speechCustomWordsFiles`) on
a host to keep the dictionary UI-owned there. To edit `suremac`'s encrypted
work dictionary, run:

```bash
AGENIX_IDENTITY=~/.config/age/suremac-pq.key \
  ./secrets/recreate-secrets.sh t3code-speech-words-work.age
```

This secret uses suremac's post-quantum identity, so the script needs
`AGENIX_IDENTITY`; see [agenix](agenix.md#edit-a-post-quantum-secret).

`nix build --no-link ./flakes/hosts/suremac#checks.aarch64-darwin.t3-speech-custom-words`
exercises the merger script, deduplication, permissions, dry-run, and
missing-secret safety behavior.

Upstream T3 Code requires OpenCode 2.0.18 or newer for its OpenCode 2
integration. Authenticate OpenCode on each host before starting threads. Home
Manager merges `userSettings` into `~/.t3/userdata/settings.json` and
`clientSettings` into `~/.t3/userdata/client-settings.json` during activation,
and profile paths keep provider binaries stable as flake pins update across
switches.

On `suremac`, Home Manager also enables the Claude provider using the active
profile binary (`<home.profileDirectory>/bin/claude`) installed by
`programs.claude-code`, exports `CLAUDE_CODE_ENABLE_TODO_TOOLS=1` in the
provider environment so T3 displays Claude Code's live task list, routes text
generation through `claudeAgent` / `claude-haiku-5-5` (`effort = "low"`), and
enables on-demand PR review guides (`reviewGuidesEnabled = true`, using
`claudeAgent` / `claude-opus-5-5` at `effort = "medium"` when **Write guide**
is clicked). Sign in with the Sure organization before starting a Claude
thread. See [Claude Code on suremac](claude-code.md).

Codex, OpenCode, and Claude threads can use the shared `review-queue` skill to review
assigned GitHub PRs. The skill uses T3's inline HTML for clickable advisor
scorecards when those tools are available. See the shared
[review queue workflow](codex.md#shared-guidance-and-skills).

On `suremac` and `tater`, the shared module instead installs `t3code-opencode`
into the active Home Manager profile and points T3 Code at
`<home.profileDirectory>/bin/t3code-opencode`. The launcher reads the existing
owner-only agenix OpenRouter key file when T3 starts OpenCode, exports
`OPENROUTER_API_KEY` only to that process, and execs
`<home.profileDirectory>/bin/opencode`. The Nix store contains the key file
path, never the key value. A missing or empty key makes the launcher fail
without printing the value. Other hosts point directly at
`<home.profileDirectory>/bin/opencode`.

## Review queue on suremac

Home Manager copies [the workflow](../flakes/hosts/suremac/t3-review-queue/review-queue.ts)
to `~/.t3/workflows/review-queue.ts`. It registers two workflows:

- **`review-queue` (v2):** Scans every **5 minutes** (skipping weekends in Chicago
  before contacting GitHub) and exposes an on-demand `webhook("scan")` trigger.
  It retires settled decision cards, diffs fingerprints, and fans out one
  `review-queue-pr` child run per changed PR (passing a short read-only list of
  sibling open PRs for coupled-release awareness). It expects the `~/sureapp`
  project, the shared `review-queue` skill, and `gh` signed in as `averagechris`.
  Avoid scheduling a second queue task.
- **`review-queue-pr` (v1):** Reviews a single PR with its own council,
  `subject(pr.url)`, thread, and decision card inside a `limit: 3` concurrency
  pool (`review-queue-pr`). At most one active review run executes per PR URL at
  a time, and failed/skipped runs retry up to 3 attempts per fingerprint.

*(The file also keeps `review-queue` v1 registered with no triggers so any
in-flight v1 decision cards finish cleanly.)*

To run the queue **on demand** (including on weekends):

- **T3 UI:** **`Cmd+K` → `Open workflows` → `Definitions` → `review-queue`**, then
  start a run with `{}` (full queue scan) or `{"prUrl": "https://github.com/org/repo/pull/123"}`
  (force-review one open, ready PR immediately).
- **CLI:**
  ```bash
  ~/.t3/bin/t3 workflow start review-queue --key "manual-$(date +%s)"
  ~/.t3/bin/t3 workflow start review-queue --input '{"prUrl":"https://github.com/org/repo/pull/123"}' --key "manual-$(date +%s)"
  ```
- **Webhook:** Run `~/.t3/bin/t3 workflow hooks` to view the secret bearer path for
  `review-queue/scan`; a `POST` to `<server-origin><path>` triggers an immediate
  authenticated scan without trusting request body fields.

The workflow can post technical comments and approve qualifying PRs under
the skill's rules. Automatic approval requires a review action that binds
the approval to the reviewed commit. T3's native review action currently
has no commit field.

The queue tracks held PRs even after the review request disappears.
A new commit, discussion, check result, or change to the PR description can
trigger another pass. It records only the snapshot taken before a completed
review of that commit, so changes during review stay queued, and merges per-PR
updates transactionally so parallel workers do not clobber each other. A draft PR
or an unpublished review by the owner pauses follow-up. Skipped work stays
eligible for a later scan. If the head moves before a reviewer posts a hold,
the queue keeps the actual reviewed commit and rechecks it on the next scan.
Approval by `averagechris` on the current commit, closure, or merge ends the hold.

When a decision needs your input, T3 shows a per-PR card, promotes the
escalation into a normal top-level sidebar thread (`Decision needed · ...`) via
`t3 thread start` (linking the PR and citing the underlying workflow review
thread ID so follow-ups can read the full review transcript), retitles and tags
the workflow run (`decision-needed`), and has the Review Queue app send a
generic macOS notification. Clicking the notification opens that sidebar thread
(falling back to the workflow review thread if top-level thread creation fails
or the local alert app has not been rebuilt yet). Routine approvals and
author-fix holds stay inside hidden workflow step threads (`workflowStep: true`)
so they do not clutter the sidebar; open any workflow thread from **`Cmd+K` →
`Open workflows` → `Needs you`** (while a card is open) or **`All runs`** →
click the `review` step. Dismissing or deferring the card takes no action on
GitHub. An unanswered card does not hold a concurrency slot and leaves later
passes free to run; a newer replacement decision on the same PR withdraws the
older card, while approvals are retired on the next scan once verified against
GitHub's current head.

Keep exclusions in `~/.local/state/t3-review-queue/skip.json` as a local JSON
array of GitHub PR URLs, and optional opted-in team review queues in
`~/.local/state/t3-review-queue/teams.json` as a local JSON array of
`org/team-slug` strings (queried with `-author:averagechris` alongside direct
review requests). Each weekday scan reads these optional files. An invalid list
stops the scan before any review starts. Home Manager leaves both lists and
T3's journal alone. The workflow assigns about a third of eligible first
reviews an extra Astra reviewer. Run `~/.local/state/t3-review-queue/astra-report.py` to read
the trial results from the local journal. Keep its output private.

### Activation and alerts

Edit the sources under `flakes/hosts/suremac/t3-review-queue/`. On activation,
Home Manager copies the workflow, the owner-only executable report, and the
two alert sources. Before replacing a file with different content, it saves
the old copy as `~/.local/state/t3-review-queue/<filename>.bak.XXXXXX` with
a unique suffix. Backups stay outside the watched directory. Restore a backup
by copying it over the corresponding destination. A later activation reapplies
the repo version. Switching to a generation without this installer leaves
the copies in place.

Activation preserves the existing app and its notification permission.
On a new Mac, install Apple's Command Line Tools. If the executable is absent,
activation builds and ad hoc signs `~/Applications/Review Queue.app` as
`local.chris.review-queue`. The T3 card still works if the build fails.
To retry or pick up changes to the alert sources, run the first command.
Run the second to request notification permission on a new Mac.

```bash
sh ~/.local/state/t3-review-queue/alerts/build.sh
"$HOME/Applications/Review Queue.app/Contents/MacOS/ReviewQueue" --authorize
```

Run the intake and checkpoint tests from the repo root with Node 24. They use
synthetic GitHub responses and never start T3 or post reviews.

```bash
node --test flakes/hosts/suremac/t3-review-queue/review-queue.test.mjs
```

## Refreshing default jj checkouts on suremac

The **Refresh default checkouts** project script runs asynchronously after T3
creates a worktree. Run it manually from the scripts menu to refresh again.
Keep **Start from origin** enabled: this hook does not choose the new branch's
base. T3's Git auto-pull skips detached HEADs, common in jj default workspaces.

The script passes `T3CODE_PROJECT_ROOT` to [Bay](bay.md#refreshing-default-checkouts)
for dotfiles and direct Sure repositories. Other projects outside `~/sureapp`
are untouched. For Sure worktrees it also checks the Git common
directory of selected siblings, or children of a `sureapp` task folder, against
their canonical paths. It ignores symlinks, never runs `--all` and does not
maintain a second list of projects. Without a worktree it refreshes just the
project repository, so a local umbrella thread does nothing.

Home Manager owns `defaultProjectScripts` on suremac. A project-specific
script list replaces those defaults entirely. T3 runs only the first setup
script; include the refresh command in a custom setup if needed. No timer
runs. Agents also refresh after merges and before using another default
checkout as evidence of current code. A skip or failure requires independent
verification of the upstream revision, not a forced sync.

`nix build --no-link ./flakes/hosts/suremac#checks.aarch64-darwin.t3-bay-refresh`
exercises the configured command against local repositories and linked worktrees.

## Local provider settings

`suremac` also declares its worktree default and idle-compaction preferences.
It clears the previously configured external OpenCode URL so T3 starts its own
OpenCode server and actually uses the launcher. T3 retains the existing server
password in its separate secret store. Home Manager's mutable
settings merge preserves other T3 preferences and per-project overrides.
These declared fields win again on the next activation if changed in the UI
(including the default and text-generation models on `suremac` and `tater`).
Fallback model choices, project overrides, and client appearance remain
UI-owned.
The sensitive `OPENROUTER_API_KEY` row previously added in T3's UI is no
longer needed for OpenCode processes launched through the wrapper; remove it
once in T3's OpenCode provider settings after confirming the new configuration
works.

After activating a changed T3 Code configuration, fully quit and reopen the
desktop app before testing a fresh OpenCode thread. An existing thread may
still refer to its previous external server session. Test resumption
separately before relying on it. A successful provider status check only
proves that OpenCode started; run a small OpenRouter completion to verify
credential delivery. Confirm the configured Experiential Labs models still
appear in T3's model picker after switching to the managed server.
If T3 shows a generic OpenCode CLI health-check error, run its configured
OpenCode launcher with `--version` in a terminal to see the specific key-file
error.

Before the first activation that clears the external server settings, keep a
private backup of the mutable settings file:

```bash
umask 077
cp -n ~/.t3/userdata/settings.json ~/.t3/userdata/settings.before-managed-opencode.json
```

Rolling back a Home Manager generation does not restore that URL because
the older declaration leaves it unspecified. If the external server is
needed again, quit T3 Code fully, restore the backup to
`~/.t3/userdata/settings.json`, keep its mode `0600`, and reopen T3 Code.
The backup can contain sensitive provider settings; keep it out of the repo.
T3 keeps provider passwords in a separate secret store, so the JSON backup
does not recover a password changed or removed independently in T3's UI.

On `suremac`, this replaces the fork desktop and its separate OpenCode 2.0.8
pin. On first launch, upstream T3 Code copies existing thread history into its
new database. The first new message in an imported thread starts a fresh
provider session with context from that history. See the
[T3 Code migration notes](https://github.com/pingdotgg/t3code/issues/14871).

Update the stable package by refreshing the `t3-code-nix` input in the root
flake and the four standalone host flakes. Keep the packaging revision
consistent across their locks and the input following the shared nixpkgs pin.
Build the target before activation using the [deployment guide](deploy.md).
