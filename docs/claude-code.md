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

The global `~/.claude/CLAUDE.md` uses the same working guidance, direnv
instructions, and installed CLI inventory as Codex, with Claude-specific
model guidance. Home Manager links the twelve shared workflows under
`~/.claude/skills/`, with their companion files. A project's own instructions
can live in `CLAUDE.md` or in `AGENTS.md`, which Claude Code reads by default
when the project has no Claude-specific instruction file.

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
