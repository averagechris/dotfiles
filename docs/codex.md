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

## Shared guidance and skills

`modules/agent-guidance.md` supplies concise explanations, smaller changes,
behavioral checks, and design judgment to Codex and OpenCode's Build and
Orchestrator agents.
Codex adds model-selection guidance and a command for loading direnv project
environments in desktop sessions.
The global guidance prefers installed CLIs for tasks they support, uses command
help for discovery, and asks for login after normal authentication refresh fails.
Connectors and browsers remain available when their capabilities fit the task
or the user requests them. On `suremac`, `extraInstructions` generates a compact
tool list from `dotfiles.opencode.agentTools`, sharing the installed command names
and concrete purposes with OpenCode rather than maintaining a second inventory.
The Codex note currently excludes `gander`, `ctx`, and `showboat`; their existing
installation and OpenCode integration are unchanged.
Datadog investigations start with the installed `pup` CLI, with the Datadog MCP
available when it fits better. If authentication fails after automatic refresh,
agents ask Chris to run `pup auth login` and then retry. Browser use remains
available for tasks that specifically need the Datadog UI.
Home Manager combines these files and `extraInstructions` into the global
`AGENTS.md`. The shared skills carry topic-specific workflows and use the same
sources in both clients. Their detailed teaching, writing, testing, and discovery
guidance is retained. `teach` shapes the explanation, `how` investigates mechanics,
and `why` investigates rationale and history. All three deploy with the Codex
module. Project discovery uses optional helper skills when available.

`modules/agent-workflows.nix` registers ten portable skills independently of
OpenCode: advisor-council, conventional-commits, test-curation, teach, project-map,
review-queue, epd-on-call, impactful-writing, technical-writing, and rust-cargo.
Their source directories remain under `modules/opencode/skills/`. Both clients consume the
same rendered sources. The registry retains strict patches, additive host
instructions, full companion directories, and bundle audits.

The Codex module also registers `how` and `why`, bringing its default set to twelve.
`modules/codex/skills.nix` adapts their existing OpenCode sources with checked
replacements. It uses available Codex delegation and session-history tools,
retains the evidence standards and complete reference directories, and leaves
OpenCode's named-agent routing intact. Workstation source playbooks remain
available when relevant tools and evidence exist.

The [initial migration](https://github.com/averagechris/dotfiles/pull/25)
intentionally limited the shared set to portable workflows, but retained
`teach`'s references to the excluded helpers. That left an incomplete teaching
workflow. The [later Thorny port](https://github.com/averagechris/dotfiles/pull/46)
adapted those helpers only for its personal service account. Those adaptations
now live in the shared Codex module so workstations receive them too.

Every registry entry has a `targets` list. Existing registrations default to
`["opencode"]`; portable registrations default to `["opencode" "codex"]`.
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
GitHub requests across repositories, including drafts. It uses independent
source-based reviews and opens a full scorecard for uncertain verdicts. A
request to review the owner's queue authorizes clear, evidence-backed technical
comments. Straightforward PRs are approved automatically when two independent
source reviews meet the score thresholds, the final verdict has high confidence,
and the approval can be attached to the reviewed commit. Substantive taste,
architecture choices, and requests for stronger guarantees beyond the PR's
agreed scope go to the user's recap. A verified failure can qualify for a
comment when the PR breaks a promise or existing requirement or materially
increases an existing risk. Consolidate reviewer findings before posting. Use
PR threads for specific findings and evidence that resolves them. Keep routine
progress in the agent session. "Just list them" and "draft only" keep the pass
read-only.

After activating the dotfiles revision, start a new session and use
`$epd-on-call` to run the first triage pass. Say "run another pass" in the same
thread to resume from its checkpoint. Home Manager installs the skill for
enabled Codex and OpenCode clients, including on personal hosts. Pi also
discovers it through `~/.agents/skills` on suremac and taro. In Pi, run
`/skill:epd-on-call`. Each pass starts with PagerDuty pages and active incidents
before checking Slack, Sentry, Datadog, and Linear. Investigate directly within
read-only access and draft updates by default. With authorization, advance the queue or delegate a
distinct investigation that needs separate capacity or expertise. Use independent
review for consequential changes or when requested. Check the existing ticket
and thread before contacting an owner. Link the Linear ticket in the handoff
ask. Update the ticket description with material changes to evidence, ownership,
or the next action. Comments can notify subscribers or post to synced Slack
threads. Keep routine progress in the agent session. After
handoff, contact the former owner only if they still have an action or asked
for updates. Escalate unacknowledged pages immediately and carry the responder
and next update deadline for each active incident into the checkpoint.
Move any earlier manually installed `~/.agents/skills/epd-on-call` directory
outside the discovery path before the first Home Manager switch.

## Model selection and outside feedback

The global guidance uses Sol 6.2 at medium reasoning for most work, steps up to
Sol 6.2 high for deeper analysis, and tries Astra 6.2 high for very detailed work.
Delegated tasks follow the same guidance. When a requested task model is
unavailable, report which fallback actually ran.

Use the shared `advisor-council` skill at consequential planning and
implementation decisions and before marking substantial work ready. The default
panel is Opus 5.5, GPT-6.2 Sol, and Gemini 4 Carbon, all at high effort. Use the
reviewers the user requests. A full council adds every applicable seat.

Two independent models must review the final implementation before code is
ready unless the user explicitly asks for a single reviewer for signoff. Verify
substantive findings before signoff. When more than three rounds are needed,
continue only if the preceding round verified a consequential fix.

Before the panel proactively seeks the user's attention, ask every available
reviewer assigned to that decision whether it would change the outcome.
Escalate only when at least one reviewer votes yes and every available
reviewer assigned to the decision agrees. Ordinary task updates report
blockers, dissent, and unavailable reviewers. The skill defines how to stop a
review and report its outcome. [Advisor council skill](../flakes/hm-modules/modules/opencode/skills/advisor-council/SKILL.md)

OpenCode can also call the optional Daybreak Blue seat through Codex CLI for
defensive reviews. See [OpenCode security reviews](opencode.md#defensive-security-reviews).
The skill's bundled OpenRouter runner uses the executor's exported key or the local
agenix key, with an isolated OpenCode session and tools denied. Keep the runner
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
nh darwin build -q --no-nom . --hostname suremac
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
`memo` and `showboat` CLIs alongside the existing coding and browser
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
