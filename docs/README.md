# Documentation Index

## Configuration

- [ChatGPT desktop](/docs/chatgpt-desktop.md) - Official Linux app on thorny, NixOS compatibility launcher, and one-command updates
- [Claude Code](/docs/claude-code.md) - suremac CLI, T3 Code provider, shared skills, and Sure account sign-in
- [agenix](/docs/agenix.md) - How secrets are encrypted, the post-quantum migration status, and the suremac pilot
- [anyrun](/docs/anyrun.md) - Anyrun launcher configuration and usage
- [automated maintenance](/docs/automated-maintenance.md) - Opt-in Michi/Sol review, native GitHub evidence gates, contextual holds, issue-only Telegram alerts, and staged auto-merge provisioning
- [audio](/docs/audio.md) - PipeWire/WirePlumber output priority, helper commands, and Eww controls
- [Blood](/docs/blood.md) - Compiler, agent skill, Helix support and release updates on suremac, taro and tater
- [cache policy](/docs/cache-policy.md) - Nix cache/key/builder matrix, CI pull/publish policy, and observability fields
- [tracy-xps](/docs/tracy-xps.md) - Dell XPS 13 setup, Plasma, updates and recovery
- [codex](/docs/codex.md) - Codex Home Manager module, shared guidance and skills, and preserved desktop configuration
- [Codex Cloud](/docs/codex-cloud.md) - Reproducible Linux tooling and advisor council setup for managed environments
- [deploy](/docs/deploy.md) - deploy-rs, quiet deploy wrapper, Darwin switch notes, and activation wrapper architecture
- [flake performance audit](/docs/flake-performance-audit.md) - 2026-07-09
  flake performance findings, benchmark caveats, and SourceHut burn-down
- [granola](/docs/granola.md) - Granola CLI Home Manager module, shell completions, agenix token seeding, suremac note sync, and historical/live meeting skills
- [grem](grem.md) - Work preferences reference, Michi-derived draft, and explicit review and adoption process
- [helium](/docs/helium.md) - Helium packaging on NixOS and KeePassXC-Browser setup on Linux and macOS
- [helix](/docs/helix.md) - Helix editor configuration and curated tree-sitter grammar runtime
- [hyprland](/docs/hyprland.md) - Hyprland window manager configuration, keybindings, and features
- [hyprland ergonomics requirements](/docs/hyprland-ergonomics-requirements.md) - Planned tater/shared Hyprland ergonomics CLI, daemon, workspace, tray, and Eww improvements
- [jj aliases](/docs/jj-aliases.md) - Compact `jj log-*` aliases for agent-friendly status, stack, and history inspection
- [jj PR workflow](/docs/jj-pr-workflow.md) - suremac-only `jj pr` helper for creating, watching, and sweeping GitHub PRs from jj workspaces
- [jj tag workflow](/docs/jj-tag-workflow.md) - Optional `jj ship --tag` and `jj tag-push` flow for annotated human/agent-created release tags
- [Bay](/docs/bay.md) - Device-wide repository and workspace operator guide
- [jj workspaces](/docs/jj-workspaces.md) - Repository-local workspace engine configuration and compatibility reference
- [LAN SSH](/docs/lan-ssh.md) - DHCP-friendly local-network host discovery, safe SSH wrappers, and host key authorization notes
- [linear-cli](/docs/linear-cli.md) - Linear CLI Home Manager module, completions, agent-facing context defaults, and hygiene automation (scheduled checks, notifications, prompt nudges, PR hygiene cache, agentic autofix)
- [manual package updates](/docs/manual-package-updates.md) - Rust flake/manual package updater, manifest enrollment, cooldowns, and fixed-hash package pins
- [Morrowind on thorny](/docs/morrowind.md) - Steam, OpenMW, and separate Rebirth and Tamriel Rebuilt profiles
- [nixos](/docs/nixos.md) - General NixOS configuration notes
- [notion-cli](/docs/notion-cli.md) - Notion CLI package, suremac installation, usage, and update notes
- [opencode](/docs/opencode.md) - OpenCode module configuration, skills, and MCP integrations
- [opencode patch lifecycle](/docs/opencode-patches.md) - Local upstream patches, validation, rationale, and removal criteria
- [pup](/docs/pup.md) - Datadog Pup CLI package, suremac Home Manager installation, OpenCode tool exposure, and update notes
- [rdny](/docs/rdny.md) - rdny browser automation CLI package input, Home Manager module, host config, and OpenCode skill
- [ssh-signing](/docs/ssh-signing.md) - Per-machine SSH commit and tag signing for git and jj, plus YubiKey (FIDO2) touch signing
- [graphical NixOS VM test](/docs/graphical-vm-test.md) - Apple Silicon graphical Hyprland/ReGreet VM smoke test and interactive driver workflow
- [flake hygiene](/docs/flake-hygiene.md) - Top-level flake input following, lock de-duplication, and Darwin closure-size checks
- [GitHub input migration](project-maps/github-input-migration/map.md) - Discovery map for replacing the remaining SourceHut flake inputs with pinned GitHub sources
- [shell](/docs/shell.md) - Shell module configuration and PATH precedence
- [sentry-cli](/docs/sentry-cli.md) - New `sentry` CLI package, suremac OpenCode integration, module decision, and update notes
- [sure-stack-context](/docs/sure-stack-context.md) - suremac private OpenCode stack-context skill for Datadog, Sentry, and Kubernetes investigations
- [suremac](/docs/suremac.md) - macOS host settings, Determinate Nix daemon settings and parallel-agent tuning, automatic time zone behavior, Spaces desktop shortcuts, Rust `sccache`, and dev cache cleanup
- [T3 Code](/docs/t3-code.md) - Upstream stable desktop on thorny, tater, suremac, and taro, with the shared OpenCode package
- [taro](/docs/taro.md) - Personal MacBook bootstrap, native apps, LAN SSH pairing, and personal Tailscale enrollment
- [dev-cache](/docs/dev-cache.md) - `dotfiles.devCache` module: sccache, periodic nix GC, cargo-sweep, Docker pruning, and the darwin root GC reminder
- [tater desktop testing](/docs/tater-desktop-testing.md) - Static and runtime checks for tater's Hyprland, greetd, Eww, display, and Wi-Fi setup
- [tater power and thermal tuning](/docs/tater-power-thermal.md) - ThinkPad T14s power, thermal, and fan-management tuning notes
- [thorny / thelio-nixos](/docs/thorny.md) - System76 Thelio remote builder, Hyprland workstation, dotfiles build-cache, and self-deploy notes
- [tom](/docs/tom.md) - Home Assistant and Calibre-Web host deployment notes
- [trainwreck](/docs/trainwreck.md) - trainwreck VPS role, deployment, and self-deploy notes
- [zeroclaw](/docs/zeroclaw.md) - Thorny's one-bot ZeroClaw Telegram assistant: personality, invitations, isolated memo stores, background scheduling, owner shell, media editing, Kagi search, and Codex login
- [yazi](/docs/yazi.md) - Yazi Home Manager module, Colemak keybindings, wrapper name, and filetype theme rule schema

## Troubleshooting

See [docs/troubleshooting/](/docs/troubleshooting/) for common issues and solutions, including:

- [Home Manager activation timeout](/docs/troubleshooting/home-manager-activation-timeout.md)
- [Home Manager App Management permission fails on macOS](/docs/troubleshooting/home-manager-app-management.md)
- [Home Manager package path collisions](/docs/troubleshooting/home-manager-package-collisions.md)
- [Hyprland invalid source path during flake evaluation](/docs/troubleshooting/hyprland-invalid-source-path.md)
- [Hyprland build fails fetching glaze with FetchContent](/docs/troubleshooting/hyprland-glaze-fetchcontent.md)
- [Activation fails on an unmaterialized `…-source/` path](/docs/troubleshooting/lazy-trees-unmaterialized-source-path.md)
- [MT7925e Wi-Fi instability on tater](/docs/troubleshooting/mt7925e-network-instability.md)
- [Sudo setuid permission error: `nobody:nogroup` ownership](/docs/troubleshooting/sudo-setuid-nobody-nogroup.md)
