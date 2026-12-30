# Host configurations

Each host is a self-contained flake that can be built and deployed independently.

## Hosts

| Host | System | Purpose | Status |
|------|--------|---------|--------|
| **suremac** | aarch64-darwin | Work MacBook | Active |
| **taro** | aarch64-darwin | Personal MacBook Pro, Apple Silicon, 48 GiB | Draft |
| **trap** | x86_64-linux | COSMIC desktop, System76 | Active |
| **thorny** | x86_64-linux | Hyprland desktop, System76 Thelio | Active |
| **tater** | x86_64-linux | ThinkPad T14s Gen 5 AMD laptop | Active |
| **trainwreck** | aarch64-linux | Hetzner VPS | Active |
| **tom** | x86_64-linux | Home server (home-assistant) | Active |
| **tracy-xps** | x86_64-linux | [Dell XPS 13 9310, KDE Plasma](/docs/tracy-xps.md) | Pull updates |
| **taz** | x86_64-linux | Linode VM, Searx | Inactive |
| **tootsie** | x86_64-linux | Linode VM, Tailscale exit node | Inactive |

## Build commands

```bash
# NixOS
nh os build . --hostname HOSTNAME
nh os switch . --hostname HOSTNAME

# macOS (Darwin)
nh darwin build . --hostname suremac
nh darwin switch . --hostname suremac

# Deploy to remote NixOS host
nix run .#deploy -- .#HOSTNAME
nix run .#deploy -- --dry-activate .#HOSTNAME  # dry-run
```

## Host structure

```
flakes/hosts/HOSTNAME/
├── flake.nix           # Flake configuration
├── flake.lock          # Locked dependencies
├── configuration.nix   # System configuration
└── hardware.nix        # Hardware config (NixOS only)
```

## Input duplication pattern

Each host flake declares nearly identical input blocks. **This is intentional** and supports flake independence:

### Why inputs are duplicated

1. **Standalone builds**: Each host can be built independently without the root flake
   ```bash
   nh os build ./flakes/hosts/trap --hostname trap
   ```

2. **Clear dependencies**: Each host explicitly declares what it needs, making dependencies transparent

3. **Flexible updates**: Individual hosts can be updated independently if needed (though `follows` keeps them synchronized)

### The `follows` pattern

All host flakes use `follows` to ensure consistent versions across the repository:

```nix
inputs = {
  base-lib.url = "path:../../base-lib";
  nixpkgs.follows = "base-lib/nixpkgs";           # Use base-lib's nixpkgs
  home-manager.follows = "base-lib/home-manager"; # Use base-lib's home-manager
  # ... other follows ...
};
```

This pattern ensures:
- All hosts use the same `nixpkgs` version
- All hosts use the same `home-manager` version
- Dependency versions are controlled from `base-lib/flake.nix`
- No version conflicts between hosts

### Not technical debt

The duplication is **not** a limitation to be refactored away. It's an architectural choice that:
- Enables independent host builds
- Makes each host's dependencies explicit
- Allows future flexibility (e.g., one host on a different nixpkgs version if needed)
- Follows Nix flake best practices for modular systems

## Special notes

- **suremac**: Uses `darwin-rebuild`, not deploy-rs
- **tom**: Requires `openssl-1.1.1w` for home-assistant (permitted in base-lib)

## Creating a new host

1. Copy an existing host directory as template (trap for NixOS, suremac for Darwin)
2. Update `flake.nix` description and hostname
3. Update `configuration.nix` with host-specific settings
4. For NixOS, generate `hardware.nix` on the target system: `nixos-generate-config --show-hardware-config`. For Darwin, confirm the chip architecture and existing macOS short username.
5. Add to root `flake.nix` inputs and outputs
6. Test: `nix flake check ./flakes/hosts/HOSTNAME`

See [personal MacBook setup](/docs/taro.md) for the `taro` bootstrap and personal automation notes.
