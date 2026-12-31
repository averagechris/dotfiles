# Blood

`suremac`, `taro` and `tater` import `homeManagerModules.blood`. A normal host
switch installs `blood` and `blood-dev`. Skip the upstream installer, the
`~/.blood/bin` PATH edit and `blood update`. Nix keeps the release binaries
beside their precompiled standard library, guides and migrations.

The [Blood Nix fork](https://github.com/averagechris/blood-nix) supplies
the compiler and tools through its overlay. It shares the host's nixpkgs,
including Clang and the macOS SDK. On Linux it patches the loader and rebuilds
the standard library for the patched compiler. A project can override `BLOOD_CC`.

Home Manager installs the compiler's Nix-managed skill
with its examples and references. OpenCode gets it on all three hosts, Codex on
both Macs and Claude Code on suremac. [Helix](helix.md) starts `blood lsp` for
`.blood` files and uses the Blood Tree-sitter grammar for highlighting and indentation.

## Try it

From the dotfiles root, use the command for the current host. A temporary
shell lets you try the CLI before activating the full configuration.

| Host | Temporary shell | Activate |
| --- | --- | --- |
| suremac | `nix shell .#darwinConfigurations.suremac.pkgs.blood` | `nh darwin switch . --hostname suremac` |
| taro | `nix shell .#darwinConfigurations.taro.pkgs.blood` | `nh darwin switch . --hostname taro` |
| tater | `nix shell .#nixosConfigurations.tater.pkgs.blood` | `nh os switch . --hostname tater` |

After switching, run `hx --health blood` to check the editor setup.
The following smoke test works in either a temporary shell or a new terminal
after activation.

```sh
blood --version
cd "$(mktemp -d)"
blood new hello && cd hello
blood test
blood run
blood check
blood lint
blood build -o ./hello
./hello
```

## Updates

Run `update-flakes` with no arguments. It refreshes the fork and selects the
newest stable [Blood release](https://github.com/anomalyco/blood/releases)
available in the locked catalog after the [seven-day cooldown](manual-package-updates.md#cooldowns).
The fork verifies release attestations and tests new entries. Its default
compiler can stay pinned while dotfiles advances. A missing release is skipped
and a fresh pin stays in place while the fork supports it. If the fork raises
its security floor above the pin, the build stops. Review the new release
before using `update-flakes --manual-packages-only --manual-package blood --ignore-cooldown`.

Use `update-flakes --check` to preview changes. To update only Blood from
the current catalog, run `update-flakes --manual-packages-only --manual-package blood`.

Review the fork revision and the upstream skill changes before switching.
The compiler, standard library, skill and Helix grammar follow the version in
`flakes/base-lib/packages/blood.nix`. The next host switch installs them together.

The wrapper defaults `BLOOD_TOOLCHAIN` to `local` and blocks self-updates.
Use the project's Nix development shell to follow a project-specific compiler pin.
