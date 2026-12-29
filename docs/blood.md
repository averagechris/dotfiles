# Blood

`suremac`, `taro` and `tater` import `homeManagerModules.blood`. A normal host
switch installs `blood` and `blood-dev`. Skip the upstream installer, the
`~/.blood/bin` PATH edit and `blood update`. Nix keeps the release binaries
beside their precompiled standard library, guides and migrations.

Both Macs need Xcode Command Line Tools. The wrapper defaults `BLOOD_CC` to
`/usr/bin/clang` on macOS. On tater, Nix patches the Linux loader and supplies
Clang just for Blood. A project can override `BLOOD_CC`.

Home Manager installs the release's [Blood skill](https://github.com/anomalyco/blood/tree/dev/skills/blood)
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

## Change versions

Blood is pre-alpha. Review the [release notes](https://github.com/anomalyco/blood/releases)
before changing the version. The wrapper defaults `BLOOD_TOOLCHAIN_AUTO=0` so
opening a project cannot automatically download a missing compiler. A project
that pins another version may need a matching Nix package. For a one-off
compatibility check, `BLOOD_TOOLCHAIN=local blood check` ignores the project pin.

Run the [manual updater](manual-package-updates.md) with the chosen version,
without the leading `v`. This command selects 0.0.26.

```sh
update-flakes --manual-packages-only --manual-package blood --manual-version blood=0.0.26
```

Compare both hashes with the release checksums. Check the tag's
`editors/zed/extension.toml` for a new grammar revision and update the parser
pin in `flakes/hm-modules/modules/blood.nix` if it changed. Repeat the smoke
test on both platforms.
