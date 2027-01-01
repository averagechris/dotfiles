# Codex

The Home Manager module at `flakes/hm-modules/modules/codex/` wraps the pinned
upstream `programs.codex` module. It is exported as
`homeManagerModules.codex`, imported by the default module, and enabled on
`suremac`. It configures the existing desktop installation without installing a
second CLI. The suremac host declares `model = "gpt-6.2-sol"` and
`model_reasoning_effort = "medium"` through `dotfiles.codex.settings`; permission
defaults remain unchanged.

```nix
dotfiles.codex = {
  enable = true;
  # Optional CLI installation on hosts without the desktop app:
  # package = pkgs.codex;
  settings = {
    # Declare only defaults you want enforced at Home Manager activation:
    # model_reasoning_effort = "medium";
  };
  # extraInstructions = "<additional host-specific guidance>";
};
```

## Desktop CLI on PATH

`suremac` appends `/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin`
to `PATH` in Zsh (`programs.zsh.envExtra` in the host config). Terminal commands
such as `codex debug models` and `codex mcp login` then use the CLI bundled with
the desktop app, and Nix profiles stay ahead of it on `PATH`. In a fresh
terminal, run `command -v codex && codex --version` to confirm.

## Shared guidance and skills

`modules/agent-guidance.md` supplies concise explanations, smaller changes,
behavioral checks, and design judgment to Codex and OpenCode's Build and
Orchestrator agents. After a disconnect, check running work and the destination
of an uncertain write before retrying, even within the same turn.
Codex adds model-selection guidance and a command for loading direnv project
environments in desktop sessions.
The global guidance prefers installed CLIs for tasks they support, uses command
help for discovery, and asks for login after normal authentication refresh fails.
Connectors and browsers remain available when their capabilities fit the task
or the user requests them. On `suremac`, `extraInstructions` generates a compact
tool list from `dotfiles.opencode.agentTools`, sharing the installed command names
and concrete purposes with OpenCode rather than maintaining a second inventory.
Datadog investigations start with the installed `pup` CLI, with the Datadog MCP
available when it fits better. If authentication fails after automatic refresh,
agents ask Chris to run `pup auth login` and then retry. Browser use remains
available for tasks that specifically need the Datadog UI.
Home Manager combines these files and `extraInstructions` into the global
`AGENTS.md`. The shared skills carry topic-specific workflows and use the same
sources across clients. Their detailed teaching, writing, testing, and discovery
guidance is retained. `teach` shapes the explanation, `how` investigates mechanics,
and `why` investigates rationale and history. Project discovery uses optional
helper skills when available.

`modules/agent-workflows.nix` registers eleven portable skills independently of
OpenCode: advisor-council, conventional-commits, test-curation, teach, project-map,
recall, review-queue, epd-on-call, impactful-writing, technical-writing, and rust-cargo.
After an interruption, `recall` checks partial edits, running work and the
destination of any uncertain write before recommending a next step.
Their source directories remain under `modules/opencode/skills/`. Both clients consume the
same rendered sources, as does [Claude Code](claude-code.md) on suremac.
The registry retains strict patches, additive host
instructions, full companion directories, and bundle audits.

`modules/agent-workflows.nix` also registers `how` and `why` for Codex and Claude
Code, bringing their default sets to thirteen. `modules/agent-research-skills.nix`
adapts their OpenCode sources with checked replacements. The adapted skills use
available delegation and session-history tools and keep the reference
directories and evidence standards. OpenCode uses its own named-agent routing.

The [initial migration](https://github.com/averagechris/dotfiles/pull/25)
intentionally limited the shared set to portable workflows, but retained
`teach`'s references to the excluded helpers. That left an incomplete teaching
workflow. The [later Thorny port](https://github.com/averagechris/dotfiles/pull/46)
adapted those helpers for its personal service account. The shared skill
registry now deploys the adapted helpers to workstations.

Every registry entry has a `targets` list. Existing registrations default to
`["opencode"]`; portable registrations default to
`["opencode" "codex" "claude-code"]`.
Each client receives its targets only while `programs.<client>.enable` is true.
Codex skills deploy to `~/.agents/skills/<name>` using the current documented
personal skill directory. OpenCode skills retain their existing XDG paths.
Codex links each complete skill directory into `~/.agents/skills`
(`recursive = false`). In ChatGPT desktop 26.928.40906, a directory-level
symlink made an otherwise identical skill appear in the Skills picker;
Home Manager's recursive file-level symlinks did not. OpenCode retains its
existing recursive deployment, and both clients use the same rendered contents.

Unmanaged skills can coexist. For example:

```nix
dotfiles.agentSkills.rust-cargo.targets = ["codex"];
dotfiles.agentSkills.teach.enable = false;
```

Other workflows coupled to OpenCode's named agent roster, Bay/jj workspace
management, or ctx history assumptions still need explicit adaptation before
opting into Codex. Host CLI skills remain OpenCode-only unless
a host adds Codex to their targets. Private skill appendices are not migrated;
never place decrypted material in Nix settings, prompt strings, or sources.

Use `review-queue` with "catch me up on my review queue" to review direct
GitHub requests across repositories, including drafts. It triages every PR
before delegating: stale or superseded drafts get a 1-line close recommendation
with zero seats, trivial green-CI PRs take 0 to 1 seat, and substantive PRs
default to two independent source reviews (`Opus 5.5` medium and `Gemini 4 Neon`
high) with targeted escalation (`Carbon` for security/infra/cross-repo, `Sol
6.1` medium for state/retry/concurrency/migrations, and `Fable` high for live
architect holds). Existing automated PR bot threads (such as Surespect, open
and resolved) are passed to seats at intake to prevent duplicates, aim the
council at cross-repo/runtime/architectural blind spots, and veto bot-driven
defensive bloat on internal tooling. A two-lane approval gate approves natural
extensions by default once zero verified blockers remain (attaching non-blocking
notes inline and binding `commit_id`), while holding brand-new architectural
concepts for Chris with a short explainer, pressure test, and 1 to 2 smaller
alternatives. A pending decision stays in the private recap. The queue skips
reviews that would only announce a hold or suggest minor polish. Public
feedback distinguishes a question that needs an answer, a fix required
before merge, and a step before rollout.
Optional suggestions leave the author free to skip them without replying.

Follow-up pushes run delta-only reviews with a cap of two
automated comment-only reviews per PR, respecting explicit author pushback. A
universal pre-post payload check runs across all GitHub text (top-level bodies,
inline comments, and replies) to enforce first-person voice, zero attribution
or third-person leaks, short 2-sentence inline comments, zero em/en dashes, and
verified external-platform claims. The recap leads with user decisions, orders
PRs by importance, and gives 1-sentence impact and merge/prod risk summaries.
"Just list them" and "draft only" keep the pass read-only.

After activating the dotfiles revision, start a new session and use
`$epd-on-call` to run the first triage pass. Say "run another pass" in the same
thread to resume from its checkpoint. Home Manager installs the skill for
enabled Codex and OpenCode clients, including on personal hosts. Pi also
discovers it through `~/.agents/skills` on suremac and taro. In Pi, run
`/skill:epd-on-call`. Each pass starts with PagerDuty pages and active incidents
before checking Slack, Sentry, Datadog, and Linear. Investigate directly within
authorized access and keep routine triage private. Under the
[coworker outreach rule](../flakes/hm-modules/modules/opencode/skills/epd-on-call/SKILL.md#coworker-outreach),
the parent verifies current ownership and an active destination account, then
gets approval for the specific ask. A former employee in an old ticket stays
out of the handoff even if their profile still resolves. Subagents return
findings and drafts to the parent. Draft new Linear issues by default and
account for indirect notifications before writing. Use independent review for
consequential changes or when requested. Escalate unacknowledged pages
immediately through the incident runbook and carry the responder and next
update deadline into the checkpoint.
Move any earlier manually installed `~/.agents/skills/epd-on-call` directory
outside the discovery path before the first Home Manager switch.

## Model selection and outside feedback

The global guidance uses Sol 6.2 at medium reasoning for most work, steps up to
Sol 6.2 high for deeper analysis, and prefers GPT-6.3 Astra high for very detailed
work. Unless the user names a provider, T3 agents prefer native Codex
`gpt-6.3-astra` with `reasoningEffort = "high"` when the active account lists it.
Otherwise they select OpenCode `openrouter/openai/gpt-6.3-astra` with
`variant = "high"` if available. This guidance does not change
the current thread, the native Codex default or Michi's separate account.

For a native Codex request, check `codex debug models` using the same binary
and account as T3. `--bundled` shows the shipped catalog, not account access.
Use `gpt-6.3-astra` only if the active catalog lists it. Report unavailable
routes and ask before substituting a provider or model.

Use the shared `advisor-council` skill at consequential planning and
implementation decisions and before marking substantial work ready; skip it for
PR descriptions, runbook prose, or small mechanical edits. Routine work starts
with two seats (`Opus 5.5` for design fit and simplicity veto, and `Gemini 4
Neon` as the default pilot seat for runtime and cross-system paths), adding
`Gemini 4 Carbon` for security, infra/Terraform, cross-repo work, or 1-vs-1
dissent, `GPT-6.1 Sol` (medium) for state, retry, concurrency, migrations, or
money/data-loss logic, `Claude Fable 5.2` for single-pass architect-hold
alternatives, and `GPT-6.2 Sol` or `GPT-6.3 Astra` on explicit request. Each seat's
`Prompt nudge` (pasted into its brief) and `Lead filter` (applied before
acting) live in one table in `references/models.md`. Use the reviewers the user
requests; a full council adds every applicable seat for a single pass.

Two independent models must review the final implementation before substantial
code is ready unless the user explicitly asks for a single reviewer for signoff.
The parent owns severity: apply each seat's `Lead filter`, verify reachability,
scope, external-platform proof, and complexity weight before acting on a
blocker, treat `Complexity` findings on equal footing with `Defect` findings,
and treat numeric scores as visibility rather than an automatic veto. The lead
records unique verified contributions in the private handoff or scorecard,
not in PR comments or a separate log. Rounds
default to two (Round 2 delta-only) with no hard maximum: Round 3 runs
autonomously only for a parent-verified blocker, and Round 4 or later requires
a short 3-line check-in with the user. Prose edits never reset code signoff.
Escalate genuine human decisions directly in a short, plain-English update
without play-by-play reviewer tallies. The skill defines how to stop a review
and report its outcome. [Advisor council skill](../flakes/hm-modules/modules/opencode/skills/advisor-council/SKILL.md)

OpenCode can also call the optional Daybreak Blue seat through Codex CLI for
defensive reviews. See [OpenCode security reviews](opencode.md#defensive-security-reviews).
Inside T3 Code on any host, every council seat (both Codex and OpenCode) and
subagent runs through T3 `delegate_task` rather than `review.sh`, `opencode run`,
or native subagent tools (with `review-daybreak.sh` only if T3 cannot select
Daybreak Blue). `review.sh` refuses to run under a T3-hosted agent (see
[Claude Code](claude-code.md#defaults-and-skills)). Outside T3, agents prefer
native subagent delegation for models available in their current harness and
use the bundled OpenRouter runner for other seats; it detects the current `jj`
or `git` checkout by default (or accepts
`--source <dir>`) and runs OpenCode with your normal configured rules and tools
so seats can inspect diffs, callers, and checks directly; pass `--no-source` for
excerpt-only or smoke-test runs in an isolated scratch directory with tools
denied. The runner uses the executor's exported key or the local agenix key.
Keep the runner
in a managed background process so slower reviews can finish while other seats
work. It reports progress and failures on stderr and writes the completed
review to stdout. Routing follows
OpenRouter's account and key policies. Pass `--zdr` before the model when the
review requires zero data retention. Carbon can be available under normal
routing and blocked under that restriction. See [Codex Cloud tooling](codex-cloud.md)
for a reproducible Linux setup.

Routing guidance is distinct from fallback defaults. The suremac TOML defaults
are Sol 6.2 with medium reasoning after activation. Explicit task model and
reasoning selections implement the routing policy and take priority over fallback values.

The official [configuration documentation](https://learn.chatgpt.com/docs/config-file/config-basic)
documents user TOML defaults for the CLI and IDE, with higher-priority overrides.
It does not establish that these defaults replace the desktop's saved selections
when grem launches a task with omitted selections. Those launches use saved
desktop defaults. Verify a fresh launch before claiming the live desktop fallback
matches the Nix declaration. Do not rewrite opaque desktop state to force it.

Editing Nix does not activate settings. A full Darwin activation may apply other
pending changes, so review the complete activation separately. A PR alone does
not change the live TOML or desktop picker.

## Writable configuration

Upstream `programs.codex.context` manages `AGENTS.md`. The desktop app retains
ownership of browser runtime paths, installed plugins, notification settings,
UI preferences, credentials, history, and worktrees. Home Manager does not link
`config.toml` into the immutable store.

`dotfiles.codex.settings` overlays declared leaf values into that writable TOML
file after linking the generation. Unrelated keys and comments survive.
Activation records only the declared values in
`dotfiles-managed-settings.json`. Removing a declaration removes its old value
only if it is still unchanged locally; app or user edits to removed values are
preserved. Current declarations win on the next activation. An empty initial
settings set does not touch the config file.

The first nonempty merge retains `config.toml.before-dotfiles` for recovery.
Malformed TOML/ownership data or an existing config symlink fails before writes.
Writes use atomic replacement and user-only permissions. Stop the app during
activation when changing settings to avoid concurrent config writes. Disabling
the module removes Home Manager links but leaves writable settings/history;
activate with `settings = {}` first to release previously managed keys.

Use `dotfiles.codex.settings.mcp_servers` for explicit additional MCP servers.
Do not mix this mode with upstream settings/plugin/marketplace config writers
or shared MCP integration; the module rejects those combinations. Native
profiles, rules, and hooks remain available through `programs.codex`. Keep
secrets in their runtime credential stores.

On `suremac`, the Sentry MCP server is declared at
`https://mcp.sentry.dev/mcp` and is enabled by default. Activate the host
configuration with `nh darwin switch . --hostname suremac`, then complete
Sentry's OAuth flow once with `codex mcp login sentry`. OAuth credentials remain
in Codex's runtime-owned credential store. This does not change GUI plugin
installation or management.

The [Whimsical remote MCP](https://whimsical.com/learn/integrations/mcp) is also
enabled on `suremac` at `https://mcp.whimsical.com/mcp`. After host activation,
run `codex mcp login whimsical` and select the intended Whimsical workspace.
The remote server needs no local Whimsical app; each connection is bound to one
workspace. OAuth credentials stay in Codex's runtime-owned credential store,
not in these dotfiles. Start a new Codex chat after connecting.

## Environment and activation

The Codex guidance uses `direnv exec <workdir> <command>` to load project
environments for shell commands in desktop sessions. The Rust skill documents
the host's compiler cache and service recovery commands.

Build and review before switching:

```sh
nix flake check ./flakes/hm-modules
nh darwin build -q --no-rom . --hostname suremac
```

The module is not activated by editing these files. After switching, start a new
Codex chat to pick up global guidance. Existing local config is preserved.

## Community patterns

- [Home Manager Codex module](https://nix-community.github.io/home-manager/options/home-manager/programs/codex.html)
  already supplies nullable package installation, context, skills, profiles,
  rules, hooks, and plugin management. This wrapper reuses those options while
  preserving this desktop app's writable config.
- [agent-skills-nix](https://github.com/Kyure-A/agent-skills-nix) uses a shared
  source catalog and per-client deployment targets. The existing dotfiles
  registry already provides rendering and source audits, so no additional flake
  dependency is needed.
- [nix-agent-wire](https://github.com/srid/nix-agent-wire) demonstrates shared
  guidance and resource directories, but its documented targets are OpenCode
  and Claude Code, not Codex.
- [Codex skill discovery](https://learn.chatgpt.com/docs/build-skills#where-codex-loads-local-skills)
  documents `~/.agents/skills` and symlink support. The upstream Home Manager
  skills option currently uses `CODEX_HOME/skills`; this registry uses the
  documented shared personal directory directly.


## Michi on Thorny

Michi's owner DM uses the pinned Codex CLI through a queued `michi-codex`
command. This is a service-user installation with its own ChatGPT login and
owner workspace, independent of the workstation's Home Manager configuration.
`flakes/hosts/thorny/personal-codex.nix` reuses the shared skill registry and
renderer for this service account. NixOS links complete skill directories into
its `~/.agents/skills` directory with the default Codex skills plus `memo` and
`rdny-browser`. Its instructions retain Thorny's Codex model and sub-agent
guidance. It uses the shared `how` adaptation and restricts `why` to repository
history, documentation, issues, and incident investigation playbooks, omitting
work-specific sources.
The owner shell and queued worker receive the personal
`memo` CLI alongside the existing coding and browser
tools. History remains available through `michi-codex-sessions`.
The tater and thorny Linux flakes serialize Memo's Rust test harness with
`RUST_TEST_THREADS=1`: its generated-command integration test copies and runs
the executable while parallel tests can inherit the copy's write descriptor,
causing Linux `ETXTBSY`. The package checks remain enabled.
Codex is encouraged to use `memo` quietly and selectively for durable project
learnings and decision history. Memo is an append-only note history with an
aligned summary tree. `wake` covers the whole selected history within its line
budget, not keyword search results. When `wake` or `note` requests a summary,
the agent summarizes the two supplied sources and submits the result with the
printed, store-pinned `nap` command. Repeat an incomplete wake until complete.
Memo makes no model calls; bare `nap` prints the next eligible request.
Notes are single lines of at most 280 UTF-8 bytes;
correct an old note by appending one that identifies what it supersedes.

Run memo from a project repository to use its project store; worktrees share
that store. Keep `--data-dir <owner workspace>/memo` explicit. Use the `default`
store only for cross-project preferences and Michi's personal context. Memo
does not combine project and default stores into one wake. Check each separately
when both are relevant. Routine reads, notes, and maintenance stay quiet, with
no usage reports or reminders. Notes are leads to verify against current code.

This profile excludes Linear, Datadog, Sentry, AWS/Kubernetes tools, work meeting
integrations, and private Sure stack context. Workstation credentials are not
copied. No Codex config, plugins, or login files are replaced.
NixOS activation applies these links and service PATH changes; editing the
module alone does not update a running Codex session.
See [the ZeroClaw runbook](zeroclaw.md#codex-coding-jobs) for login, execution,
job results, and the worker's isolation from other chats.

## Worker checks

The root `michi-codex` flake check exercises queued jobs, cancellation, restart
recovery, and owner followups with a fake Codex process. On Linux its temporary
fixtures live in the sandbox's `/dev/shm` so synchronous state writes do not
make five-second worker deadlines depend on persistent-disk contention. The
production worker keeps its durable `fsync` behavior. Darwin uses the builder's
normal temporary directory.

```sh
direnv exec . nix build --no-link .#checks.x86_64-linux.michi-codex
```

### Phone host identity

The phone's `michi-codex-remote.service` runs as workstation user `chris`, with
the real home and existing `.codex` profile. It uses that user's SSH and Git
configuration rather than the bot profile's wrappers or credential environment.
The bot shell and queued worker retain their isolated service-user profile.
See [phone access](zeroclaw.md#phone-access) for self-deploy behavior, pairing
and live identity checks. Existing workstation Codex configuration is preserved.
