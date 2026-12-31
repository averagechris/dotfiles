# Manual package updates

Most dependencies in this repository are flake inputs and are updated through
lockfiles. A small set of tools is intentionally packaged from fixed upstream
release archives or pinned source revisions instead. The update metadata for
those packages lives in:

```text
manual-package-updates.json
```

The manifest is data-driven. Set a package's `enabled` field to `false` to
unenroll it persistently from automated manual-package update runs. For one-off
runs, use `--skip-manual-package` or select a single package with
`--manual-package`.

## Running updates

The main updater is a Rust tool exposed by the top-level flake and installed in
the dev shell:

```bash
update-flakes --check
update-flakes
```

Outside the dev shell, use the flake app:

```bash
nix run .#update-flakes -- --check
nix run .#update-flakes
```

For GitHub flake inputs, the updater passes credentials to Nix for lock updates
and cooldown lookups. It uses `GH_TOKEN`, then `GITHUB_TOKEN`, then the existing
`gh` login for `github.com` when `gh` is on PATH. Nix keeps any GitHub token
already set in its configuration. With no credential available, the updater
uses Nix's normal unauthenticated fetches. The updater adds credentials only
to the child process configuration for flake operations.

By default, the updater handles both flake inputs and manifest-enrolled manual
packages. Use these flags to change scope:

```bash
update-flakes --no-manual-packages          # flake inputs only
update-flakes --manual-packages-only        # manual packages only
update-flakes --manual-package helium-bin   # one manual package only
update-flakes --skip-manual-package pi-coding-agent
```

The flake updater, shared-pin CI, and scheduled maintenance share the
`canonical_locks` list in `maintenance/policy.json`. List dependency locks
before their consumers and put the root lock last. The updater uses `git` or
`jj` on PATH to copy tracked working files into a temporary directory,
including local edits to tracked flake declarations. Each parent sees the
candidate locks produced for its children. `--check` reports the result without
changing the checkout. Apply
mode publishes the resulting locks after all flake updates succeed.

The updater prefetches the manifest's release asset URLs with
`nix store prefetch-file --json` and rewrites the package `version` plus fixed
hashes in the referenced Nix file.

A package can set `versionCatalog` to a local flake output listing the versions
it supports. Blood uses the fork's verified releases at or above its security
floor. The fork owns the hashes, so the manifest lists no assets for Blood.
Check and apply use the candidate locks. Manual-only updates use the current
locks. Even an explicit version or a cooldown override must be in the catalog.

By default, `update-flakes` captures noisy child command output and prints only a
compact progress summary plus actionable skips or failures. Pass `--show-output`
or set `UPDATE_FLAKES_SHOW_OUTPUT=1` to stream full `nix flake update` output
when debugging.

To exercise check and apply with local Git flakes and an actual Nix store,
run `cargo test --manifest-path tools/update-flakes/Cargo.toml --test lock_updates -- --ignored`
from the Rust dev shell.

## Cooldowns

The opt-in [Michi maintenance workflow](automated-maintenance.md) independently
checks trusted-base policy, coordinated locks, enrolled release metadata and
cooldowns, native builds, and contextual hold exit conditions. Running the normal
updater alone never authorizes lifting a hold or merging its output.

Manual package updates share the same default cooldown window as fast-moving
flake inputs: 7 days unless overridden with `--cooldown-days` or
`FLAKE_UPDATE_COOLDOWN_DAYS`. No flake inputs are cooldown-gated by default;
pass `--cooldown-inputs` or set `FLAKE_UPDATE_COOLDOWN_INPUTS` to gate specific
flake inputs. Manifest packages opt into cooldowns with
`"cooldown": true` and can override the global day count with `"cooldownDays"`.
For GitHub releases the updater skips prereleases and checks each release's
publication date, newest first. It stops at the first eligible release or
the current pin. This keeps a recent pin in place during its cooldown.
Explicit `--manual-version` updates warn when the updater cannot determine
the release age. Review the release before specifying a version.

Use `--ignore-cooldown` only after reviewing fresh upstream releases.

## Currently tracked manual packages

| Package | File | Status |
| --- | --- | --- |
| [`blood`](blood.md) | `flakes/base-lib/packages/blood.nix` | Stable releases in the locked Blood catalog, including the skill and Helix grammar |
| `notion-cli` | `flakes/base-lib/packages/notion-cli.nix` | Enabled; requires explicit `--manual-version` |
| `helium-bin` | `flakes/base-lib/packages/helium-bin.nix` | Enabled; latest version from GitHub releases |
| `pup` | `flakes/base-lib/packages/pup.nix` | Enabled; requires explicit `--manual-version` |
| `sentry` | `flakes/base-lib/packages/sentry.nix` | Enabled; requires explicit `--manual-version` |

## Maintained fork inputs

Keep the maintained forks (`blood-nix`, `linear-cli`, `starship-jj`, `zeroclaw`) and
other GitHub tools at the same merged revisions in the root
lock and every standalone host or shared-module lock that consumes them.
Thorny pins both `memo` and `zeroclaw` by revision in
`flakes/hosts/thorny/flake.nix`. Advance those URLs before running the updater
and check that Thorny's `memo` matches the root override.
Slack is no longer a dotfiles flake input.

## eMudhra certificate mitigation (2026-10-20)

The shared `nixpkgs` input was held at
`e4d4e5154c52da44a9e5a4895d270cffa1ecb6fc` until the `nixos-unstable` channel
included both the `cacert` 3.131.1 and uv 0.13.4 fixes. The channel revision
`02c087f3fe673c9e317f206a627cb6b910336dbe` contains the NixOS system
certificate blacklist, but predates that `cacert` fix, which is needed by
Darwin and direct `pkgs.cacert` consumers. The hold in `maintenance/policy.json`
still requires every candidate to contain `02c087f`, `baa8279`, and `e4d4e51`
and to meet the minimum `cacert` and uv versions. Keep
`original.ref = "nixos-unstable"` and make every canonical lockfile in
`maintenance/policy.json` use the same revision. `e4d4e51` also includes the
[System76 module installation fix](https://github.com/NixOS/nixpkgs/pull/575724)
needed for thorny to build with the newer kernel module certificate checks.

On 2026-12-08 the pin moved to channel revision
`c555305170f8bdcc9d420912c04cdf3d6d61d08c`, which contains all three commits
and ships `cacert` 3.131.1 and uv 0.13.10. An owner commit moved the hold's
`revision` in `maintenance/policy.json` to `c555305`, so maintenance candidates
retain it and any later move must prove the exit conditions again. Evidence
gathered on suremac: the `cacert` bundle rejected both endpoints below with
error 60 while GitHub succeeded, and uv 0.13.10 trusted a local CA supplied
through `SSL_CERT_FILE` and rejected an unrelated one. The Linux system-bundle
probe was not run; x86_64-linux `cacert` on both revisions builds from the same
`certdata.txt` with no extra blacklist, so it carries the certificates `e4d4e51`
shipped. `/etc/nix/macos-keychain.crt` still accepts both endpoints;
that bundle is exported from the macOS Keychain and does not change with
nixpkgs, so the host attestation would fail on either revision. See
[nixpkgs c555305 compatibility overrides](#nixpkgs-c555305-compatibility-overrides)
for the package fixes that revision needed.

Before moving the pin, verify the `cacert` version and repeat the certificate
checks against both the direct endpoint and Sectigo cross-sign endpoint:

```bash
curl_bin="$(nix build --no-link --print-out-paths .#darwinConfigurations.suremac.pkgs.curl)/bin/curl"
"$curl_bin" --version | head -n 1  # Confirm the output names OpenSSL.
for bundle in \
  /etc/ssl/certs/ca-certificates.crt \
  /etc/nix/macos-keychain.crt; do
  "$curl_bin" --disable --cacert "$bundle" --silent --show-error --output /dev/null \
    https://github.com/ || exit 1
for endpoint in \
  https://dv-g3b-emudhra.we-have-a-problem.com/ \
  https://dv-g3b-aaa-emudhra.we-have-a-problem.com/; do
  if "$curl_bin" --disable --cacert "$bundle" \
    --silent --show-error --output /dev/null "$endpoint"; then
    echo "unexpected TLS success: $endpoint using $bundle" >&2
    exit 1
  else
    status=$?
    test "$status" -eq 60 || exit "$status"
  fi
done
done
```

Both checks pass only when the trusted Nix-store OpenSSL curl rejects both
certificates with error 60 for each bundle and GitHub succeeds. Network or DNS
errors do not pass. The eMudhra advisory homepage is a healthy HTTPS site, so do
not use it as a rejection test. Run this after the target system
bundle has been updated. Repeat the same check with
`--cacert /etc/nix/macos-keychain.crt` to check the Nix daemon's separately
exported macOS Keychain bundle. Updating the system bundle does not update that
file. An input update alone does not prove every Nixpkgs-managed or
application-bundled trust store has the fix.
Nixpkgs tracks its bundled certificate updates in
[issue #576475](https://github.com/NixOS/nixpkgs/issues/576475).

This mitigation follows the
[eMudhra advisory](https://emudhra.we-have-a-problem.com/) and the nixpkgs
fixes in [PR #576390](https://github.com/NixOS/nixpkgs/pull/576390) and
[PR #576347](https://github.com/NixOS/nixpkgs/pull/576347). Nixpkgs-managed
bundled certificates need separate verification after the pin changes.
Manually installed browsers such as Helium and Chrome have separate update
paths and may need an update and restart before their trust state changes.

## nixpkgs c4761e97 compatibility overrides

- On Darwin, Clang 23 rejects three image pointers in WezTerm’s bundled Cairo.
  The shared overlay matches the slots to Cairo’s `void **` API for the
  2026-12-21 snapshot. Remove the override once the unmodified Darwin package
  builds again. The [upstream build log](https://hydra.nixos.org/build/358383465)
  shows the failure.
- Nixpkgs removed `cargo-sweep`. The [dev-cache job](dev-cache.md) uses a
  local package to keep time-based cleanup working with both Cargo layouts.

## nixpkgs c555305 compatibility overrides

The December 2 bump to `c555305` (#95) merged after only a lockfile comparison
and broke the suremac build; #101 reverted it. The bump returned with these
overrides. Build each native host before merging a `nixpkgs` bump.

- **OpenCode:** nixpkgs Bun 1.4.4 cannot apply OpenCode 2.0.26's dependency
  patches. OpenCode builds with its declared Bun 1.4.2; see the
  [OpenCode Bun pin](opencode-patches.md#bun-pin).
- **Rust crates with bundled C libraries:** nixpkgs' cargo setup hook now tells
  `aws-lc-sys`, `libgit2-sys`, and `libsqlite3-sys` to link system libraries
  that these flakes do not provide. `granola-cli`, `linear-cli`, `starship-jj`,
  `ctx`, and `zeroclaw` set `dontCargoUseSystemLibs = true` where they are
  consumed (`flakes/hm-modules/modules/granola.nix`, `linear-cli/default.nix`,
  `jujutsu/default.nix`, the suremac and tater host configs, and
  `flakes/hosts/thorny/zeroclaw.nix`). Drop an
  override once its upstream flake adds the system library or opts out itself.
- **KeePassXC:** KeePassXC is now a Qt6 package, so the Darwin Qt5
  `qtmacextras` and `ld64.lld` override was removed.
