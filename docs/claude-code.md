# Claude Code on suremac

Home Manager installs the pinned `claude` CLI and enables the Claude provider
in T3 Code. Launch `claude` from a project directory, or choose Claude when
starting a new T3 Code thread.

If you installed the CLI in the user Nix profile before the first successful
Darwin switch, remove that profile entry with `nix profile remove claude-code`
after confirming that `/etc/profiles/per-user/chris/bin/claude --version` works.
The user profile comes first on PATH.

## Sign in

Run `claude auth login` and select the Sure organization in Anthropic's
browser flow. If Sure requires SSO, run `claude auth login --sso`.
Confirm the active account with `claude auth status --text`. Claude Code
stores its login locally and T3 Code uses the same CLI login.

## Defaults and skills

The CLI starts with Opus 5.5 at high effort. Home Manager merges these defaults
into the writable `~/.claude/settings.json` on activation. Other preferences
and plugins can be managed in Claude Code. T3 Code has its own model and effort
picker for each thread.

The user settings disable Claude Code's built-in commit co-author trailer,
pull request footer, and cloud or Remote Control session links. These settings
apply to the CLI and Claude threads in T3 Code. Start a fresh Claude thread to
pick up changes to these settings.

The global `~/.claude/CLAUDE.md` uses the same working guidance, direnv
instructions, and installed CLI inventory as Codex, with Claude-specific
model guidance. Home Manager links the thirteen shared workflows, including
`recall` for recovering interrupted work, under
`~/.claude/skills/`, with their companion files. A project's own instructions
can live in `CLAUDE.md` or in `AGENTS.md`, which Claude Code reads by default
when the project has no Claude-specific instruction file.

Inside T3 Code, Claude Code lists T3's `delegate_task` as the deferred
`mcp__t3-code__delegate_task` tool. The shared guidance treats any listed T3
`delegate_task` tool, deferred or not, as the signal to run council seats
through T3. As a backstop, the advisor council's `review.sh` OpenRouter runner
exits with an error under a T3-hosted agent: `T3CODE_THREAD_ID` (Claude Code
and Codex) or `T3CODE_CLI_PATH` (all T3-started processes, including the shared
OpenCode server) is set, and `TERM_PROGRAM` is not `t3code`. T3's integrated
terminal sets `TERM_PROGRAM=t3code`, so a standalone CLI started there can still
use the runner. Skill and guidance edits reach Claude Code only after a suremac
switch; check `readlink ~/.claude/skills/advisor-council` when a session follows
old text.

## Sentry and Whimsical

Claude Code stores user-scoped MCP registrations in its writable
`~/.claude.json`. To register the same remote endpoints used by Codex on a new
installation, run:

```sh
claude mcp add --scope user --transport http sentry https://mcp.sentry.dev/mcp
claude mcp add --scope user --transport http whimsical https://mcp.whimsical.com/mcp
```

Use `/mcp` in Claude Code to authorize each service with the intended account.
Organizational policies can govern which servers load.
