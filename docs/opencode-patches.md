# OpenCode patch lifecycle

The shared base-lib overlay applies repository-owned patches to the source
from the pinned `github:anomalyco/opencode/v2` flake input. The package is pinned
at revision `4617210822bdbb31e5749751afbfb4584ccedac8`, OpenCode 2.0.26, the
final commit on the `v2` branch. Upstream releases now come from `dev`
(v2.4.x). The patch
list lives in `flakes/base-lib/overlays/default.nix`, and patch files live under
`flakes/base-lib/patches/opencode/` so the separately consumed flake includes them.

Run `scripts/check-opencode-patches.sh` after changing a patch or updating the
OpenCode input. It dry-runs every patch against the locked source and reports
whether each patch is needed, stale because upstream contains it, or broken by
upstream drift. Applicability is not behavior evidence. Run the focused upstream
test carried by a patch and build the patched Home Manager package.

## Active patches

`show-models-without-release-date.patch` keeps a non-positive V2 model release
timestamp unknown when adapting it to the web app's legacy model shape. Without
the patch, timestamp zero becomes `1970-01-01`, causing the model picker's age
filter to hide config-defined models by default. Remove it when upstream
preserves unknown release dates in this adapter.

The retired environment-assignment patch stripped static assignment prefixes
from permission resources produced by the legacy shell scanner. OpenCode's
compatibility contract instead requires the legacy and portable scanners to
produce the same raw resource, including the assignment prefix. The patch broke
that parity. It could also expose commands that run during assignment expansion
before the named executable, including Bash prompt and arithmetic expansions,
to a rule intended only for that executable. The module now keeps upstream's
raw permission resource and does not normalize environment-prefixed commands.

## Retired v1 patches

The v2 migration removes three v1 patches:

- Bun tolerance is upstream in `nix/opencode.nix`. The derivation changes the Bun
  version mismatch from an error to a warning, and the package builds with
  nixpkgs Bun 1.3.13 while upstream declares Bun 1.4.2.
- Nested permission and question routing is native in v2. The root TUI uses
  `data.session.family(rootID)` and gathers both `permission.list(sessionID)` and
  `form.list(sessionID)` across the complete family. Upstream's transport test
  `recursively hydrates blockers for direct and transitive descendants` covers
  a grandchild form, while the same transport hydrates permissions for every
  recursively discovered child. The v1 `packages/tui` patch targeted code and
  SDK types that no longer own this behavior.
- The old Drizzle journal workaround is not carried forward. V2 has explicit
  tests that import unnamed journal rows by their timestamp and reject unknown
  timestamps instead of guessing that the first N migrations completed. Keeping
  the old count-based fallback would weaken that migration safety check.

## Local node-modules derivation override

V2's `nix/node_modules.nix` now reads `packages/cli/package.json` and filters the
install for `packages/cli`, but its install phase still recursively copies every
completed `node_modules` tree. The Home Manager module therefore retains the
direct-to-output override. It injects a copy to `$out` immediately after the
upstream cache-directory setup, runs the inherited build there, then removes
non-module files and empty directories.

The marker assertion requires one exact upstream setup line, so build-phase
drift fails evaluation. `scripts/check-opencode-node-modules-install.sh` compares
the transformed install with the old install using nested modules, symlinks, and
an executable fixture. Remove the override once upstream installs directly into
the output, or once an upstream replacement passes the same output-equivalence
check.

## Bun pin

OpenCode 2.0.26 declares `bun@1.4.2`. Under nixpkgs Bun 1.4.4, `bun install`
fails to apply OpenCode's `@silvia-odwyer/photon-node@0.3.4` patch, so
`flakes/base-lib/packages/opencode-bun.nix` rebuilds nixpkgs' Bun package from
the 1.4.2 release archives. Both `flakes/base-lib/overlays/default.nix` and
`flakes/hm-modules/flake.nix` pass it to OpenCode's `node_modules.nix` and
`opencode.nix` only; every other package keeps nixpkgs Bun. With the declared
Bun version, the dependency trees match upstream's `nix/hashes.json` on every
platform, so neither overlay overrides the fixed-output hash. Remove the pin
when the OpenCode input moves to a release whose `packageManager` matches the
nixpkgs Bun version. The direct-to-output install override remains to avoid
the second recursive copy.

To verify the Linux package without building the host system closure:

```sh
direnv exec . nix build --no-link \
  '.#nixosConfigurations.thorny.config.home-manager.users.chris.programs.opencode.package'
```

On Darwin, build the suremac package:

```sh
direnv exec . nix build --no-link \
  '.#darwinConfigurations.suremac.config.home-manager.users.chris.programs.opencode.package'
```

## Update checklist

When the pinned OpenCode revision changes:

1. Confirm every lock graph that contains the OpenCode input has the same
   revision and only the OpenCode node changed.
2. Compare the root `package.json` `packageManager` Bun version with
   `opencode-bun.nix` and nixpkgs Bun. Update or drop the pin to match.
3. Run `scripts/check-opencode-patches.sh` and the focused upstream tests from
   each active patch.
4. Run `scripts/check-opencode-node-modules-install.sh` while the local install
   override remains.
5. Build the actual Home Manager package for aarch64-darwin and run `--version`
   with isolated `HOME` and XDG directories. Do not activate the configuration
   as part of package validation.
