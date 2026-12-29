{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.dotfiles.devCache;
  macosNixMaintenance = import ../../base-lib/macos-nix-maintenance.nix {
    inherit pkgs;
    blockCacheClients = true;
    user = config.home.username;
  };

  # Start the sccache daemon from a clean service environment. Without this, the
  # daemon is auto-started by whichever compile happens first and inherits that
  # process's environment; on macOS a daemon started inside a nix shell (where
  # DEVELOPER_DIR points at the nix Apple SDK) poisons every later C compile
  # through /usr/bin/cc's xcselect shim with "error: tool 'clang' not found".
  #
  # `sccache --start-server` daemonizes and exits after spawning the real
  # server. Do not combine it with launchd KeepAlive or systemd Restart=always:
  # the service manager will repeatedly re-run this script, `--stop-server` will
  # kill the healthy daemon on every loop, and clients racing that loop report
  # "server looks like it shut down unexpectedly" before compiling locally.
  serverScript = pkgs.writeShellApplication {
    name = "dotfiles-sccache-server";
    runtimeInputs = [
      pkgs.sccache
    ];
    text = ''
      export SCCACHE_DIR=${lib.escapeShellArg cfg.sccache.directory}
      export SCCACHE_CACHE_SIZE=${lib.escapeShellArg cfg.sccache.cacheSize}
      # Never idle out: an exited daemon would get lazily restarted by an
      # arbitrary client with an arbitrary environment.
      export SCCACHE_IDLE_TIMEOUT=0

      # Take over from any rogue server started by a client.
      sccache --stop-server >/dev/null 2>&1 || true
      sccache --start-server
    '';
  };

  cleanupScript = pkgs.writeShellApplication {
    name = "dotfiles-dev-cache-cleanup";
    runtimeInputs =
      [
        pkgs.coreutils
        pkgs.findutils
        pkgs.nix
        pkgs.sccache
      ]
      ++ lib.optionals cfg.cargoSweep.enable [
        pkgs.cargo # cargo-sweep runs cargo metadata to locate target directories.
        (pkgs.callPackage ../../base-lib/packages/cargo-sweep.nix {})
      ]
      ++ lib.optional cfg.baySweep.enable config.dotfiles.jujutsu.workflowPackage
      ++ lib.optional cfg.docker.enable pkgs.docker-client;
    text = ''
      set -uo pipefail

      log() {
        printf '[%s] %s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" "$*"
      }

      available_kib() {
        df -Pk "$1" | tail -n 1 | tr -s ' ' | cut -d ' ' -f 4
      }

      root_available_kib() {
        local available
        available=$(available_kib / 2>/dev/null) || return 1
        if ! [[ "$available" =~ ^[0-9]+$ ]]; then
          return 1
        fi
        printf '%s\n' "$available"
      }

      root_available_gib() {
        local available
        available=$(root_available_kib) || {
          printf 'unknown\n'
          return 1
        }
        printf '%s\n' "$((available / 1024 / 1024))"
      }

      root_is_low_disk() {
        local available
        available=$(root_available_kib) || return 1
        [ "$available" -lt ${toString (cfg.cleanup.lowDisk.minFreeGiB * 1024 * 1024)} ]
      }

      # pressure_mode is only meaningful when the low-disk pressure phase is
      # enabled; keep the --pressure flag accepted (as a no-op) otherwise so
      # the documented CLI stays stable across hosts.
      pressure_mode=0
      while [ "$#" -gt 0 ]; do
        case "$1" in
          --pressure)
            pressure_mode=1
            ;;
          *)
            log "unknown argument: $1"
            exit 2
            ;;
        esac
        shift
      done

      ${lib.optionalString (!cfg.cleanup.lowDisk.enable) ''
        if [ "$pressure_mode" -eq 1 ]; then
          log "--pressure requested but low-disk pressure cleanup is disabled; running normal cleanup"
        fi
      ''}

      ${
        if pkgs.stdenv.hostPlatform.isDarwin
        then ''
          # GC and the Darwin self-update share this lock. The readiness check
          # happens in the cheap launchd wrappers; this closes the remaining
          # race where both jobs observe available headroom at the same time.
          maintenance_state_dir=${lib.escapeShellArg macosNixMaintenance.stateDir}
          lock_file=${lib.escapeShellArg macosNixMaintenance.lockFile}
          mkdir -p "$maintenance_state_dir"

          if ! /usr/bin/shlock -f "$lock_file" -p $$; then
            log "another Nix maintenance job is active; deferring cleanup"
            exit 75
          fi
          release_lock() {
            lock_pid=$(cat "$lock_file" 2>/dev/null || true)
            if [ "$lock_pid" = "$$" ]; then
              rm -f "$lock_file"
            fi
          }
          trap release_lock EXIT
          trap 'exit 130' INT
          trap 'exit 143' TERM
        ''
        else ''
          lock_dir="''${XDG_RUNTIME_DIR:-''${TMPDIR:-/tmp}}/dotfiles-dev-cache-cleanup.lock"
          if mkdir "$lock_dir" 2>/dev/null; then
            cleanup_lock() {
              rmdir "$lock_dir" 2>/dev/null || true
            }
            trap cleanup_lock EXIT
          else
            log "another dev-cache-cleanup instance is running; exiting"
            exit 0
          fi
        ''
      }

      export SCCACHE_DIR=${lib.escapeShellArg cfg.sccache.directory}
      export SCCACHE_CACHE_SIZE=${lib.escapeShellArg cfg.sccache.cacheSize}

      log "root filesystem usage before cleanup"
      df -h / || true

      log "sccache stats (server is managed by the supervised sccache-server service)"
      sccache --show-stats || true

      ${lib.optionalString cfg.baySweep.enable ''
        log "sweeping stale Bay workspace artifacts idle for ${cfg.baySweep.idle}"
        if ! bay sweep --all --idle ${lib.escapeShellArg cfg.baySweep.idle}; then
          log "Bay discovery/configuration failed; continuing other reclaimers and completing this attempt with warnings"
        fi
      ''}

      ${lib.optionalString cfg.nixGc.enable ''
        log "nix store usage before garbage collection"
        df -h /nix || true

        # This single command applies user-profile retention and then collects
        # unrooted store paths. Generation deletion affects only user profiles.
        # Root-owned darwin system profile generations under
        # /nix/var/nix/profiles are never deleted by an unprivileged run, and
        # every store path referenced by any remaining generation is a GC
        # root, so the current and previous darwin system generations always
        # survive this job.
        log "deleting user profile generations older than ${toString cfg.nixGc.olderThanDays} days"
        if ! nix-collect-garbage --delete-older-than ${lib.escapeShellArg "${toString cfg.nixGc.olderThanDays}d"}; then
          log "user profile generation pruning failed; continuing cleanup"
        fi

        log "nix store usage after garbage collection"
        df -h /nix || true
      ''}

      ${lib.optionalString (cfg.nixGc.rootGcReminder.enable && pkgs.stdenv.hostPlatform.isDarwin) ''
        # Unprivileged GC never removes root-owned darwin system generations,
        # so remind about the manual root-level cleanup once they pile up. The
        # suggested command keeps the most recent generations, so the current
        # and immediately previous darwin profiles always survive.
        system_generations=$(find /nix/var/nix/profiles -maxdepth 1 -name 'system-*-link' 2>/dev/null | wc -l | tr -d ' ')
        log "darwin system profile has $system_generations root-owned generations (unprivileged GC cannot remove them)"
        if [ "$system_generations" -gt ${toString cfg.nixGc.rootGcReminder.maxSystemGenerations} ]; then
          log "reminder: run the manual root-level GC, keeping recent rollback targets:"
          log "  sudo nix-env --profile /nix/var/nix/profiles/system --delete-generations +5 && sudo nix-collect-garbage"
          /usr/bin/osascript -e "display notification \"$system_generations darwin system generations accumulated. Run the root GC cleanup (command in dev-cache-cleanup.log).\" with title \"Nix maintenance\"" || true
        fi
      ''}

      ${lib.optionalString cfg.cargoSweep.enable ''
        log "sweeping cargo target artifacts untouched for ${toString cfg.cargoSweep.staleDays} days"
        ${lib.concatMapStringsSep "\n" (root: ''
            if [ -d ${lib.escapeShellArg root} ]; then
              cargo-sweep sweep --recursive --time ${toString cfg.cargoSweep.staleDays} ${lib.escapeShellArg root} || true
            else
              log "cargo sweep root ${lib.escapeShellArg root} does not exist; skipping"
            fi
          '')
          cfg.cargoSweep.roots}
      ''}

      ${lib.optionalString cfg.docker.enable ''
        if ! docker info >/dev/null 2>&1; then
          log "docker daemon is unavailable; skipping Docker/OrbStack cleanup"
        else
          log "docker disk usage before cleanup"
          docker system df || true

          log "pruning Docker/OrbStack builder cache older than ${cfg.docker.retention} with max-used-space ${cfg.docker.builderMaxUsedSpace}"
          docker builder prune \
            --all \
            --force \
            --filter ${lib.escapeShellArg "until=${cfg.docker.retention}"} \
            --max-used-space ${lib.escapeShellArg cfg.docker.builderMaxUsedSpace} || true

          log "pruning stopped containers, dangling images, and unused networks older than ${cfg.docker.retention}"
          docker container prune --force --filter ${lib.escapeShellArg "until=${cfg.docker.retention}"} || true
          docker image prune --force --filter ${lib.escapeShellArg "until=${cfg.docker.retention}"} || true
          docker network prune --force --filter ${lib.escapeShellArg "until=${cfg.docker.retention}"} || true

          ${lib.optionalString cfg.docker.pruneVolumes ''
          log "pruning unused Docker volumes"
          docker volume prune --force || true
        ''}

          log "docker disk usage after cleanup"
          docker system df || true
        fi
      ''}

      ${lib.optionalString cfg.cleanup.lowDisk.enable ''
        if [ "$pressure_mode" -eq 1 ] || root_is_low_disk; then
          log "low-disk pressure cleanup triggered: $(root_available_gib) GiB free on /; threshold is ${toString cfg.cleanup.lowDisk.minFreeGiB} GiB"
          ${lib.optionalString (cfg.cleanup.lowDisk.notify && pkgs.stdenv.hostPlatform.isDarwin) ''
          /usr/bin/osascript -e "display notification \"Low disk cleanup started ($(root_available_gib) GiB free; threshold ${toString cfg.cleanup.lowDisk.minFreeGiB} GiB).\" with title \"Dev cache cleanup\"" || true
        ''}

          ${lib.optionalString cfg.nixGc.enable ''
          log "low-disk: aggressively collecting nix garbage"
          ${lib.optionalString cfg.baySweep.enable ''
            log "low-disk: sweeping Bay workspace artifacts idle for ${cfg.baySweep.pressureIdle}"
            if ! bay sweep --all --idle ${lib.escapeShellArg cfg.baySweep.pressureIdle}; then
              log "low-disk: Bay discovery/configuration failed; continuing other reclaimers and completing this attempt with warnings"
            fi
          ''}
          ${
            if cfg.cleanup.lowDisk.deleteOldUserGenerations
            then ''
              log "low-disk: deleting all old user profile generations and collecting unrooted store paths"
              if ! nix-collect-garbage -d; then
                log "low-disk: user profile generation pruning/store GC failed; continuing cleanup"
              fi
            ''
            else ''
              log "low-disk: collecting unrooted nix store paths"
              if ! nix-collect-garbage; then
                log "low-disk: store GC failed; continuing cleanup"
              fi
            ''
          }
          log "low-disk: nix store usage after aggressive garbage collection"
          df -h /nix || true
        ''}

          ${lib.optionalString cfg.cargoSweep.enable ''
          log "low-disk: sweeping cargo target artifacts untouched for ${toString cfg.cleanup.lowDisk.cargoSweepStaleDays} days"
          ${lib.concatMapStringsSep "\n" (root: ''
              if [ -d ${lib.escapeShellArg root} ]; then
                cargo-sweep sweep --recursive --time ${toString cfg.cleanup.lowDisk.cargoSweepStaleDays} ${lib.escapeShellArg root} || true
              else
                log "cargo sweep root ${lib.escapeShellArg root} does not exist; skipping"
              fi
            '')
            cfg.cargoSweep.roots}
        ''}

          ${lib.optionalString cfg.docker.enable ''
          if ! docker info >/dev/null 2>&1; then
            log "low-disk: docker daemon is unavailable; skipping Docker/OrbStack cleanup"
          else
            log "low-disk: pruning Docker/OrbStack builder cache older than ${cfg.cleanup.lowDisk.dockerRetention} with max-used-space ${cfg.cleanup.lowDisk.dockerBuilderMaxUsedSpace}"
            docker builder prune \
              --all \
              --force \
              --filter ${lib.escapeShellArg "until=${cfg.cleanup.lowDisk.dockerRetention}"} \
              --max-used-space ${lib.escapeShellArg cfg.cleanup.lowDisk.dockerBuilderMaxUsedSpace} || true

            log "low-disk: pruning stopped containers, dangling images, and unused networks older than ${cfg.cleanup.lowDisk.dockerRetention}"
            docker container prune --force --filter ${lib.escapeShellArg "until=${cfg.cleanup.lowDisk.dockerRetention}"} || true
            docker image prune --force --filter ${lib.escapeShellArg "until=${cfg.cleanup.lowDisk.dockerRetention}"} || true
            docker network prune --force --filter ${lib.escapeShellArg "until=${cfg.cleanup.lowDisk.dockerRetention}"} || true

            ${lib.optionalString cfg.docker.pruneVolumes ''
            log "low-disk: pruning unused Docker volumes"
            docker volume prune --force || true
          ''}

            log "low-disk: docker disk usage after pressure cleanup"
            docker system df || true
          fi
        ''}
        else
          log "low-disk pressure cleanup not needed: $(root_available_gib) GiB free on /; threshold is ${toString cfg.cleanup.lowDisk.minFreeGiB} GiB"
        fi
      ''}

      log "root filesystem usage after cleanup"
      df -h / || true
    '';
  };

  scheduledCleanupScript = pkgs.writeShellApplication {
    name = "dotfiles-dev-cache-scheduled-cleanup";
    runtimeInputs = [pkgs.coreutils];
    text = ''
      set -uo pipefail

      state_dir=${lib.escapeShellArg macosNixMaintenance.stateDir}
      last_run_file="$state_dir/last-cleanup"
      due_after=${toString cfg.cleanup.intervalSeconds}
      now=$(date +%s)

      if [ -f "$last_run_file" ]; then
        last_run=$(cat "$last_run_file" 2>/dev/null || true)
        if [[ "$last_run" =~ ^(0|[1-9][0-9]{0,10})$ ]]; then
          last_run=$((10#$last_run))
          if [ "$last_run" -le "$now" ] && [ $((now - last_run)) -lt "$due_after" ]; then
            exit 0
          fi
        fi
      fi

      # This is intentionally only a process snapshot plus cheap load-average
      # reads. A busy Mac exits successfully and launchd tries this wrapper
      # again; no Nix command is used to inspect the daemon.
      if ! ${lib.getExe macosNixMaintenance.readyCheck}; then
        exit 0
      fi

      mkdir -p "$state_dir"
      # Every attempt that acquired the maintenance lock and completed is
      # stamped, including logged Bay/configuration or reclaimer warnings, to
      # avoid a rapid retry loop. Exit 75 is the only unstamped lock deferral.
      if ${lib.getExe cleanupScript}; then
        date +%s >"$last_run_file"
      else
        status=$?
        if [ "$status" -ne 75 ]; then
          exit "$status"
        fi
      fi
    '';
  };

  lowDiskCleanupScript = pkgs.writeShellApplication {
    name = "dotfiles-dev-cache-low-disk-cleanup";
    runtimeInputs = [
      pkgs.coreutils
    ];
    text = ''
      set -uo pipefail

      available_kib() {
        df -Pk / | tail -n 1 | tr -s ' ' | cut -d ' ' -f 4
      }

      available=$(available_kib 2>/dev/null) || {
        printf '[%s] low-disk check deferred: filesystem availability could not be read\n' \
          "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" >&2
        exit 0
      }
      if ! [[ "$available" =~ ^[0-9]+$ ]]; then
        printf '[%s] low-disk check deferred: invalid filesystem availability: %s\n' \
          "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" "$available" >&2
        exit 0
      fi

      threshold=${toString (cfg.cleanup.lowDisk.minFreeGiB * 1024 * 1024)}
      if [ "$available" -lt "$threshold" ]; then
        printf '[%s] low disk detected: %s GiB free on /; threshold is ${toString cfg.cleanup.lowDisk.minFreeGiB} GiB\n' \
          "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" \
          "$((available / 1024 / 1024))"
        ${lib.optionalString pkgs.stdenv.hostPlatform.isDarwin ''
        if ! ${lib.getExe macosNixMaintenance.readyCheck}; then
          exit 0
        fi
      ''}
        if ${lib.getExe cleanupScript}; then
          ${lib.optionalString pkgs.stdenv.hostPlatform.isDarwin ''
        state_dir=${lib.escapeShellArg macosNixMaintenance.stateDir}
        mkdir -p "$state_dir"
        date +%s >"$state_dir/last-cleanup"
      ''}
          exit 0
        else
          status=$?
        fi
        if [ "$status" -eq 75 ]; then
          exit 0
        fi
        exit "$status"
      fi
    '';
  };

  # Rust link-step dispatcher for macOS. nixpkgs can only ship the open-source
  # classic ld64, which is by far the slowest Mach-O linker still in use, so
  # dev shells never see Apple's fast closed-source rewrite ("ld-prime",
  # Xcode 15+). Prefer a manually installed Apple linker when its version says
  # it is the new one; otherwise fall back to nixpkgs lld. Classic Apple
  # installs are never preferred because lld beats them. The version probe
  # costs one short-lived process per link, which is noise next to the link
  # itself.
  #
  # Version strings distinguish the implementations:
  #   classic:  @(#)PROGRAM:ld PROJECT:ld64-956.6   (frozen in the 900s)
  #   ld-prime: @(#)PROGRAM:ld PROJECT:ld-1267      (1015.7 and up)
  rustLinkerDispatch = pkgs.writeShellScript "dotfiles-rust-ld-dispatch" ''
    for candidate in \
      /Library/Developer/CommandLineTools/usr/bin/ld \
      /Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/ld
    do
      [ -x "$candidate" ] || continue
      version=$("$candidate" -v 2>&1 \
        | ${pkgs.gnused}/bin/sed -n 's/.*PROJECT:ld\(64\)\{0,1\}-\([0-9][0-9]*\).*/\2/p' \
        | ${pkgs.coreutils}/bin/head -n 1)
      if [ -n "$version" ] && [ "$version" -ge 1000 ]; then
        exec "$candidate" "$@"
      fi
    done
    exec ${lib.getExe' pkgs.lld "ld64.lld"} "$@"
  '';
  rustLinkerCargoConfig = ''

    [target.aarch64-apple-darwin]
    rustflags = ["-C", "link-arg=--ld-path=${rustLinkerDispatch}"]

    [target.x86_64-apple-darwin]
    rustflags = ["-C", "link-arg=--ld-path=${rustLinkerDispatch}"]
  '';
in {
  options.dotfiles.devCache = {
    enable = lib.mkEnableOption "dev cache management: shared Rust compilation cache and periodic nix/cargo/docker cleanup jobs";

    sccache = {
      cacheSize = lib.mkOption {
        type = lib.types.nonEmptyStr;
        default = "50G";
        description = ''
          Maximum local sccache size. sccache applies this limit as an LRU cache
          while compiling, so it can replace duplicated per-project Cargo target
          artifacts without growing indefinitely.
        '';
      };

      directory = lib.mkOption {
        type = lib.types.nonEmptyStr;
        default = "${config.home.homeDirectory}/.cache/sccache";
        defaultText = lib.literalExpression ''"\${config.home.homeDirectory}/.cache/sccache"'';
        description = "Directory used for the local sccache disk cache.";
      };

      disableOpencodeIncremental = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          Disable Cargo incremental compilation for commands run inside
          OpenCode so isolated agent workspaces can share complete crate
          outputs through sccache. Interactive shells retain Cargo's normal
          incremental-build behavior.
        '';
      };
    };

    rustLinker = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = pkgs.stdenv.hostPlatform.isDarwin;
        defaultText = lib.literalExpression "pkgs.stdenv.hostPlatform.isDarwin";
        description = ''
          Configure Cargo to link Apple targets through a dispatcher that
          prefers a manually installed Apple "ld-prime" linker (Xcode 15+
          Command Line Tools or Xcode.app) and falls back to nixpkgs lld.
          Both are far faster than the classic ld64 that nixpkgs dev shells
          provide. sccache never caches the link step, so the linker
          dominates warm iterative builds. Only affects macOS; projects can
          still override via their own target rustflags or RUSTFLAGS.
        '';
      };
    };

    rustDevProfileDebug = lib.mkOption {
      type = lib.types.nullOr lib.types.nonEmptyStr;
      default = "line-tables-only";
      example = "full";
      description = ''
        Value for `[profile.dev] debug` in the generated
        `~/.cargo/config.toml`. The default keeps file:line info for
        backtraces, panics, and profilers while dropping full variable-level
        debuginfo, shrinking both codegen and link input. Set to `"full"` to
        restore complete debugger stepping machine-wide, or `null` to omit
        the profile section entirely. Individual projects override this via
        their own `Cargo.toml` profiles; a one-off full-debug build can use
        `CARGO_PROFILE_DEV_DEBUG=2 cargo build`.
      '';
    };

    cleanup = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          Enable the periodic dev cache cleanup job (launchd on macOS, a
          systemd user timer on Linux).
        '';
      };

      intervalSeconds = lib.mkOption {
        type = lib.types.ints.positive;
        default = 86400;
        description = ''
          Number of seconds between cleanup runs. On macOS, launchd does not wake
          a sleeping laptop to run the job.
        '';
      };

      retryIntervalSeconds = lib.mkOption {
        type = lib.types.ints.positive;
        default = 900;
        description = ''
          On macOS, number of seconds between cheap due/activity checks. A full
          cleanup still runs no more often than <literal>intervalSeconds</literal>.
          Frequent checks let a cleanup deferred by active work or sleep use the
          next headroom window instead of waiting for another full interval.
        '';
      };

      lowDisk = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            Enable a lightweight low-disk monitor that checks the root filesystem
            more frequently than the full periodic cleanup. When free space drops
            below <literal>minFreeGiB</literal>, it runs the cleanup job, which
            can escalate to the low-disk pressure cleanup phase.
          '';
        };

        checkIntervalSeconds = lib.mkOption {
          type = lib.types.ints.positive;
          default = 1800;
          description = ''
            Number of seconds between low-disk checks. The check is intentionally
            cheap and only starts the full cleanup when the root filesystem is
            below <literal>minFreeGiB</literal>.
          '';
        };

        minFreeGiB = lib.mkOption {
          type = lib.types.ints.positive;
          default = 30;
          description = ''
            Minimum desired free space on the root filesystem. If a cleanup run
            ends below this threshold, the low-disk pressure phase runs.
          '';
        };

        deleteOldUserGenerations = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = ''
            During low-disk pressure cleanup, run
            <literal>nix-collect-garbage -d</literal> before
            <literal>nix-collect-garbage -d</literal>. This removes old user
            profile generations while collecting the store, but still cannot remove root-owned darwin system
            generations from an unprivileged job.
          '';
        };

        cargoSweepStaleDays = lib.mkOption {
          type = lib.types.ints.positive;
          default = 1;
          description = ''
            More aggressive Cargo artifact staleness window used only during the
            low-disk pressure cleanup phase.
          '';
        };

        dockerRetention = lib.mkOption {
          type = lib.types.nonEmptyStr;
          default = "24h";
          description = ''
            More aggressive Docker prune age filter used only during the
            low-disk pressure cleanup phase.
          '';
        };

        dockerBuilderMaxUsedSpace = lib.mkOption {
          type = lib.types.nonEmptyStr;
          default = "10GB";
          description = ''
            Tighter Docker builder cache budget used only during the low-disk
            pressure cleanup phase.
          '';
        };

        notify = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = ''
            On macOS, post a notification when the low-disk pressure cleanup
            phase starts.
          '';
        };
      };
    };

    nixGc = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          Run `nix-collect-garbage --delete-older-than <olderThanDays>d` to
          delete old user profile generations and collect unrooted store paths.
          Unprivileged generation deletion only affects user
          profile generations (home-manager, `nix profile`); root-owned darwin
          system generations are never removed, so the current and previous
          system profiles always remain rollback targets.
        '';
      };

      olderThanDays = lib.mkOption {
        type = lib.types.ints.positive;
        default = 7;
        description = ''
          Retention window in days for user profile generations before nix
          garbage collection.
        '';
      };

      rootGcReminder = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = ''
            On macOS, post a notification from the cleanup job when root-owned
            darwin system generations accumulate beyond
            <literal>maxSystemGenerations</literal>, reminding that the manual
            root-level GC is due. The suggested command keeps the most recent
            generations so the previous darwin profile is never lost.
          '';
        };

        maxSystemGenerations = lib.mkOption {
          type = lib.types.ints.positive;
          default = 10;
          description = ''
            Notify when the count of darwin system profile generations exceeds
            this threshold.
          '';
        };
      };
    };

    baySweep = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Sweep stale generated artifacts in all configured Bay repositories before Nix store GC.";
      };
      idle = lib.mkOption {
        type = lib.types.nonEmptyStr;
        default = "14d";
        description = "Bay workspace idle duration used by scheduled cleanup.";
      };
      pressureIdle = lib.mkOption {
        type = lib.types.nonEmptyStr;
        default = "3d";
        description = "More aggressive Bay workspace idle duration used under low-disk pressure.";
      };
    };

    cargoSweep = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          Run `cargo-sweep` in the periodic cleanup job to delete stale Cargo
          target artifacts (per-file, based on last use) under
          <literal>roots</literal>. Removed artifacts are rebuilt on demand and
          mostly restored from sccache.
        '';
      };

      staleDays = lib.mkOption {
        type = lib.types.ints.positive;
        default = 7;
        description = ''
          Age in days passed to `cargo-sweep sweep --time`; target artifacts
          not used within this window are deleted. Worst case, swept artifacts
          are recompiled (mostly from sccache) on the next build.
        '';
      };

      roots = lib.mkOption {
        type = lib.types.listOf lib.types.nonEmptyStr;
        default = ["${config.home.homeDirectory}/projects"];
        defaultText = lib.literalExpression ''["''${config.home.homeDirectory}/projects"]'';
        description = ''
          Directories scanned recursively by cargo-sweep for Cargo target
          directories.
        '';
      };
    };

    docker = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          Include the Docker/OrbStack pruning phase in the cleanup job and
          install the Docker CLI. When enabled on a host without a running
          Docker-compatible daemon, the phase is skipped gracefully at runtime.
        '';
      };

      retention = lib.mkOption {
        type = lib.types.nonEmptyStr;
        default = "336h";
        description = ''
          Docker prune age filter for containers, dangling images, networks, and
          builder cache. The value is passed to Docker as `until=<value>`.
        '';
      };

      builderMaxUsedSpace = lib.mkOption {
        type = lib.types.nonEmptyStr;
        default = "30GB";
        description = ''
          Storage budget passed to `docker builder prune --max-used-space`. This
          keeps recent build cache around for active projects while still
          trimming old OrbStack/Docker build artifacts.
        '';
      };

      pruneVolumes = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = ''
          Also prune unused Docker volumes. Disabled by default because volumes
          often contain local database or queue state for stopped dev stacks.
        '';
      };
    };
  };

  config = lib.mkIf cfg.enable {
    # Host-specific appendix for the base rust-cargo skill registered by the
    # shared agent-workflows module; deployed to each enabled client target.
    dotfiles.agentSkills.rust-cargo.extraText = ''
      ## This host: managed sccache (dotfiles.devCache)

      - `~/.cargo/config.toml` sets `rustc-wrapper = sccache` and a supervised
        server runs as a user service; treat the cache as always-on.
      - Never clear `RUSTC_WRAPPER`. Slow or timed-out builds are not sccache
        failures; re-run with a larger tool timeout instead.
      - Only after an error that explicitly implicates sccache: retry once with
        `SCCACHE_DISABLE=1 cargo ...` and report the failure. If it persists,
        restart the managed server: `sccache --stop-server || true`, then
        `launchctl kickstart gui/$(id -u)/org.nix-community.home.sccache-server`
        (macOS) or `systemctl --user restart sccache-server` (Linux).
      ${lib.optionalString cfg.sccache.disableOpencodeIncremental ''
        - OpenCode commands run with `CARGO_INCREMENTAL=0` by design so isolated
          agent workspaces share complete crate outputs through sccache. Do not
          re-enable it in OpenCode unless a human asks.
      ''}'';

    home.packages =
      [
        cleanupScript
        pkgs.sccache
      ]
      ++ lib.optional (cfg.cleanup.enable && pkgs.stdenv.hostPlatform.isDarwin) scheduledCleanupScript
      ++ lib.optional cfg.cleanup.lowDisk.enable lowDiskCleanupScript
      ++ lib.optional cfg.docker.enable pkgs.docker-client;

    home.sessionVariables = {
      RUSTC_WRAPPER = lib.getExe pkgs.sccache;
      SCCACHE_DIR = cfg.sccache.directory;
      SCCACHE_CACHE_SIZE = cfg.sccache.cacheSize;
      SCCACHE_IDLE_TIMEOUT = "0";
    };

    home.file.".cargo/config.toml".text =
      ''
        [build]
        rustc-wrapper = "${lib.getExe pkgs.sccache}"

        [env]
        SCCACHE_DIR = "${cfg.sccache.directory}"
        SCCACHE_CACHE_SIZE = "${cfg.sccache.cacheSize}"
        SCCACHE_IDLE_TIMEOUT = "0"
      ''
      + lib.optionalString (cfg.rustDevProfileDebug != null) ''

        [profile.dev]
        debug = "${cfg.rustDevProfileDebug}"
      ''
      + lib.optionalString (cfg.rustLinker.enable && pkgs.stdenv.hostPlatform.isDarwin) rustLinkerCargoConfig;

    # Incremental rustc outputs are tied to one target directory and cannot be
    # cached by sccache. OpenCode agents commonly build in short-lived isolated
    # jj workspaces, so favor machine-wide sccache reuse only for their shell
    # commands while preserving incremental builds in interactive shells.
    xdg.configFile."opencode/plugins/dotfiles-rust-cache.js" = lib.mkIf (config.programs.opencode.enable && cfg.sccache.disableOpencodeIncremental) {
      source = ./opencode/plugins/dotfiles-rust-cache.js;
    };

    launchd.agents.sccache-server = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
      enable = true;
      config = {
        ProgramArguments = [
          (lib.getExe serverScript)
        ];
        RunAtLoad = true;
        ProcessType = "Background";
        LowPriorityIO = true;
        # launchd's per-job soft default is only 256 even when interactive
        # shells have a much higher limit. sccache hashes compiler inputs in
        # parallel and can exhaust 256 descriptors on large generated crates
        # such as aws-sdk-s3, failing otherwise healthy Cargo builds with
        # "Too many open files".
        SoftResourceLimits.NumberOfFiles = 16384;
        StandardOutPath = "${config.home.homeDirectory}/Library/Logs/sccache-server.log";
        StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/sccache-server.log";
      };
    };

    launchd.agents.dev-cache-cleanup = lib.mkIf (cfg.cleanup.enable && pkgs.stdenv.hostPlatform.isDarwin) {
      enable = true;
      config = {
        ProgramArguments = [
          (lib.getExe scheduledCleanupScript)
        ];
        StartInterval = cfg.cleanup.retryIntervalSeconds;
        RunAtLoad = true;
        ProcessType = "Background";
        LowPriorityIO = true;
        StandardOutPath = "${config.home.homeDirectory}/Library/Logs/dev-cache-cleanup.log";
        StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/dev-cache-cleanup.log";
      };
    };

    launchd.agents.dev-cache-low-disk-cleanup = lib.mkIf (cfg.cleanup.enable && cfg.cleanup.lowDisk.enable && pkgs.stdenv.hostPlatform.isDarwin) {
      enable = true;
      config = {
        ProgramArguments = [
          (lib.getExe lowDiskCleanupScript)
        ];
        StartInterval = cfg.cleanup.lowDisk.checkIntervalSeconds;
        ProcessType = "Background";
        LowPriorityIO = true;
        StandardOutPath = "${config.home.homeDirectory}/Library/Logs/dev-cache-cleanup.log";
        StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/dev-cache-cleanup.log";
      };
    };

    systemd.user.services.sccache-server = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
      Unit = {
        Description = "Supervised sccache server";
      };
      Service = {
        Type = "forking";
        ExecStart = lib.getExe serverScript;
        ExecStop = "${lib.getExe pkgs.sccache} --stop-server";
        Restart = "on-failure";
        Nice = 10;
        IOSchedulingClass = "idle";
      };
      Install = {
        WantedBy = ["default.target"];
      };
    };

    systemd.user.services.dev-cache-cleanup = lib.mkIf (cfg.cleanup.enable && pkgs.stdenv.hostPlatform.isLinux) {
      Unit = {
        Description = "Dev cache cleanup (nix GC, cargo sweep, docker prune)";
      };
      Service = {
        Type = "oneshot";
        ExecStart = lib.getExe cleanupScript;
        Nice = 10;
        IOSchedulingClass = "idle";
      };
    };

    systemd.user.services.dev-cache-low-disk-cleanup = lib.mkIf (cfg.cleanup.enable && cfg.cleanup.lowDisk.enable && pkgs.stdenv.hostPlatform.isLinux) {
      Unit = {
        Description = "Dev cache low-disk cleanup check";
      };
      Service = {
        Type = "oneshot";
        ExecStart = lib.getExe lowDiskCleanupScript;
        Nice = 10;
        IOSchedulingClass = "idle";
      };
    };

    systemd.user.timers.dev-cache-cleanup = lib.mkIf (cfg.cleanup.enable && pkgs.stdenv.hostPlatform.isLinux) {
      Unit = {
        Description = "Periodic dev cache cleanup";
      };
      Timer = {
        OnStartupSec = "15min";
        OnUnitActiveSec = "${toString cfg.cleanup.intervalSeconds}s";
      };
      Install = {
        WantedBy = ["timers.target"];
      };
    };

    systemd.user.timers.dev-cache-low-disk-cleanup = lib.mkIf (cfg.cleanup.enable && cfg.cleanup.lowDisk.enable && pkgs.stdenv.hostPlatform.isLinux) {
      Unit = {
        Description = "Periodic dev cache low-disk cleanup check";
      };
      Timer = {
        OnStartupSec = "5min";
        OnUnitActiveSec = "${toString cfg.cleanup.lowDisk.checkIntervalSeconds}s";
      };
      Install = {
        WantedBy = ["timers.target"];
      };
    };
  };
}
