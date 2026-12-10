# Home Manager App Management permission fails on macOS

Darwin hosts in this repo use `targets.darwin.linkApps` (with trampolines in
`~/Applications/Home Manager Trampolines`) specifically so notarized Nix apps
such as `T3 Code (Beta).app` can update by repointing a symlink without needing
macOS App Management permission.

You can still hit App Management errors (`Operation not permitted (1)`) on:

- **One-time migration** from an older `targets.darwin.copyApps` directory where
  `~/Applications/Home Manager Apps` is a real directory containing a previously
  launched notarized `.app` bundle.
- Any host or module that explicitly re-enables `targets.darwin.copyApps`.

## Recovering from a blocked directory or copyApps error

Check the directory and app named in the error, for example on suremac:

```bash
ls -ledO@ "$HOME/Applications/Home Manager Apps" \
  "$HOME/Applications/Home Manager Apps/T3 Code (Beta).app"
```

Quit the affected app and either:

1. Use Finder to move the old `~/Applications/Home Manager Apps` directory (or
   just the affected `.app` bundle) out of `~/Applications`, then retry the
   switch. For T3 Code, thread history and settings live under `~/.t3`.
2. Or open Apple's Terminal, enable it under **System Settings → Privacy & Security
   → App Management**, quit and reopen Terminal, and retry the switch:

```bash
nh darwin switch . --hostname suremac
```

Terminal has a stable installation path. macOS can drop an App Management
grant when a Nix-installed ad-hoc-signed terminal (such as WezTerm) moves to a
new store path.

If activation reports `Permission denied (13)`, check the owner of `Home Manager
Apps` and the affected bundle. If the directory is root-owned, restore its
ownership:

```bash
sudo chown "$(id -un):$(id -gn)" "$HOME/Applications/Home Manager Apps"
```

If the affected bundle is a root-owned directory, restore its ownership before
retrying:

```bash
sudo chown -R "$(id -un):$(id -gn)" "$HOME/Applications/Home Manager Apps/<affected app>.app"
```
