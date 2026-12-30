{
  config,
  inputs,
  lib,
  pkgs,
  ...
}: let
  # Hyprland's upstream Nix package reads VERSION from its fileset-filtered
  # source while constructing GIT_TAG. With --no-build evaluation this can try
  # to read an unrealised source store path, so provide the tag from the flake
  # source directly instead.
  hyprlandPackage =
    (inputs.hyprland.packages.${pkgs.stdenv.hostPlatform.system}.hyprland.override {
      makeWrapper = pkgs.makeBinaryWrapper;
    }).overrideAttrs (old: {
      # hyprpm's CMakeLists requires glaze 7.x while nixpkgs ships 8.x, and the
      # SameMajorVersion package check makes 8.x invisible to find_package. Set
      # the glaze_DIR cache variable directly so find_package loads the glaze-v7
      # config file without any prefix-path search, and configure never falls
      # back to a FetchContent git clone, which cannot run inside the sandbox.
      # A nativeBuildInputs entry was tried before and CI showed configure still
      # missed the package, so discovery is bypassed entirely here.
      cmakeFlags = (old.cmakeFlags or []) ++ ["-Dglaze_DIR=${pkgs.glaze-v7}/share/glaze"];
      env =
        (old.env or {})
        // {
          GIT_TAG = "v${lib.removeSuffix "\n" (builtins.readFile "${inputs.hyprland}/VERSION")}";
        };
    });
  hyprlandPortalPackage = inputs.hyprland.packages.${pkgs.stdenv.hostPlatform.system}.xdg-desktop-portal-hyprland.override {
    hyprland = hyprlandPackage;
  };

  thornyStatus = pkgs.writeShellApplication {
    name = "thorny-status";
    runtimeInputs = with pkgs; [
      coreutils
      gnugrep
      gnused
      lm_sensors
      nix
      procps
      systemd
      tailscale
      util-linux
    ];
    text = ''
      set -uo pipefail

      section() { printf '\n== %s ==\n' "$*"; }

      section "Host"
      hostnamectl --static 2>/dev/null || hostname
      uptime

      section "Load and memory"
      printf 'Load average: '
      cut -d' ' -f1-3 /proc/loadavg
      free -h

      section "Disk"
      df -h / /nix 2>/dev/null || df -h /

      section "Nix store"
      du -sh /nix/store 2>/dev/null || true

      section "Active Nix builds"
      if pgrep -af 'nix build|nix-store|nix .*realise|nix .*realize|nix-daemon --stdio' >/dev/null; then
        pgrep -af 'nix build|nix-store|nix .*realise|nix .*realize|nix-daemon --stdio'
      else
        echo "No obvious active Nix build processes."
      fi

      section "Thermals"
      sensors 2>/dev/null || echo "No sensors output available."

      section "System76 power"
      systemctl --no-pager --lines=0 status system76-power.service 2>/dev/null \
        | sed -n '1,6p' \
        || echo "system76-power.service is unavailable or inactive."

      section "Tailscale"
      tailscale status --peers=false 2>/dev/null || echo "Tailscale status unavailable."
    '';
  };

  dotfilesHostBuildCache = pkgs.writeShellApplication {
    name = "dotfiles-host-build-cache";
    runtimeInputs = with pkgs; [
      coreutils
      gitMinimal
      nix
      util-linux
    ];
    text = ''
      set -euo pipefail

      state_dir="/var/lib/dotfiles-host-build-cache"
      result_dir="$state_dir/results"
      revision_dir="$state_dir/revisions"
      log_dir="$state_dir/logs"
      lock_file="$state_dir/build.lock"
      rev_file="$state_dir/last-successful-rev"
      repo_url="https://github.com/averagechris/dotfiles"

      mkdir -p "$result_dir" "$revision_dir" "$log_dir"

      exec 9>"$lock_file"
      if ! flock -n 9; then
        echo "Another dotfiles host build-cache run is already active; exiting."
        exit 0
      fi

      rev=$(git ls-remote "$repo_url" refs/heads/main | cut -f1)
      if ! [[ "$rev" =~ ^[0-9a-f]{40}$ ]]; then
        echo "Failed to resolve a valid 40-character GitHub main revision for $repo_url: $rev" >&2
        exit 1
      fi
      flake_ref="git+$repo_url?rev=$rev"

      if [ -f "$rev_file" ] && [ "$(cat "$rev_file")" = "$rev" ]; then
        roots_complete=true
        for host in trap thorny tom tracy-xps tater trainwreck; do
          if [ "$(readlink "$result_dir/$host" 2>/dev/null || true)" != "$revision_dir/$rev/$host" ] \
            || [ ! -e "$result_dir/$host" ]; then
            roots_complete=false
            break
          fi
        done
        if [ "$roots_complete" = true ]; then
          echo "dotfiles-host-build-cache: revision $rev was already fully successful; skipping before Nix evaluation"
          exit 0
        fi
        echo "dotfiles-host-build-cache: revision marker matched $rev but result roots were incomplete; rebuilding"
      fi

      echo "dotfiles-host-build-cache: stage=build revision=$rev flake_ref=$flake_ref"
      echo "dotfiles-host-build-cache: nix_version=$(nix --version)"
      echo "dotfiles-host-build-cache: current_system=$(nix eval --raw --impure --expr builtins.currentSystem --no-write-lock-file 2>/dev/null || printf unknown)"
      for key in substituters trusted-public-keys builders builders-use-substitutes max-jobs cores; do
        value=$(nix config show "$key" 2>/dev/null || nix show-config "$key" 2>/dev/null || printf unknown)
        echo "dotfiles-host-build-cache: $key=$value"
      done

      hosts=(
        trap
        thorny
        tom
        tracy-xps
        tater
        trainwreck
      )

      failed=0
      build_result_dir="$revision_dir/$rev"
      mkdir -p "$build_result_dir"
      x86_start=$(date +%s)
      for host in "''${hosts[@]}"; do
        log="$log_dir/$host.log"
        host_start=$(date +%s)
        echo "== Building $host at $rev from $flake_ref =="
        if [ "$host" = trainwreck ]; then
          plan_log="$log_dir/$host-dry-run.log"
          if nix build \
            --accept-flake-config \
            --dry-run \
            "$flake_ref#nixosConfigurations.$host.config.system.build.toplevel" \
            > >(tee "$plan_log") \
            2> >(tee -a "$plan_log" >&2); then
            echo "Captured $host dry-run planning in $plan_log"
          else
            echo "Diagnostic dry-run planning failed for $host; continuing to actual build" >&2
          fi
          trainwreck_start=$(date +%s)
        fi
        if nix build \
          --accept-flake-config \
          --print-build-logs \
          --out-link "$build_result_dir/$host" \
          "$flake_ref#nixosConfigurations.$host.config.system.build.toplevel" \
          > >(tee "$log") \
          2> >(tee -a "$log" >&2); then
          echo "Built $host: $(readlink "$build_result_dir/$host")"
        else
          echo "Failed to build $host; see $log" >&2
          failed=1
        fi
        host_end=$(date +%s)
        echo "Elapsed $host: $((host_end - host_start))s"
        if [ "$host" = tater ]; then
          x86_end=$host_end
          echo "Elapsed x86-hosts trap/thorny/tom/tracy-xps/tater: $((x86_end - x86_start))s"
        elif [ "$host" = trainwreck ]; then
          echo "Elapsed trainwreck aarch64/QEMU build: $((host_end - trainwreck_start))s"
        fi
      done

      if [ "$failed" -eq 0 ]; then
        for host in "''${hosts[@]}"; do
          new_link="$result_dir/.$host.$rev"
          ln -sfn "$build_result_dir/$host" "$new_link"
          mv -Tf "$new_link" "$result_dir/$host"
        done
        tmp_rev=$(mktemp "$state_dir/.last-successful-rev.XXXXXX")
        printf '%s\n' "$rev" >"$tmp_rev"
        mv -f "$tmp_rev" "$rev_file"
        echo "dotfiles-host-build-cache: revision $rev fully successful; state updated atomically"
        for old_dir in "$revision_dir"/*; do
          [ -d "$old_dir" ] || continue
          [ "$old_dir" = "$build_result_dir" ] && continue
          rm -rf -- "$old_dir" || echo "Warning: failed to remove stale result roots at $old_dir" >&2
        done
      fi

      exit "$failed"
    '';
  };
in {
  imports = [
    inputs.nixos-modules.nixosModules.common
    inputs.nixos-modules.nixosModules.desktopCommon
    inputs.nixos-modules.nixosModules.networking
    inputs.nixos-modules.nixosModules.sound
    inputs.nixos-modules.nixosModules.sudoDeploy
    inputs.nixos-modules.nixosModules.selfDeploy
    inputs.nixos-modules.nixosModules.tailscale
    inputs.nixos-modules.nixosModules.virtualization
    inputs.nixos-modules.nixosModules.isRemoteBuilder
    inputs.nixos-modules.nixosModules.users.chris
    inputs.nixos-modules.nixosModules.hyprlandDesktop
    ./hardware.nix
    ./morrowind.nix
    ./zeroclaw.nix
    ./maintenance.nix
    inputs.agenix.nixosModules.default
    inputs.nixos-hardware.nixosModules.system76
    inputs.nixos-hardware.nixosModules.common-cpu-amd
    inputs.nixos-hardware.nixosModules.common-gpu-amd
    inputs.nixos-hardware.nixosModules.common-cpu-amd-pstate
    inputs.nixos-hardware.nixosModules.common-pc-ssd
  ];

  dotfiles.hyprland-desktop.enable = true;
  programs.hyprland.package = hyprlandPackage;
  programs.hyprland.portalPackage = hyprlandPortalPackage;
  xdg.portal.extraPortals = lib.mkForce [
    config.programs.hyprland.portalPackage
    pkgs.xdg-desktop-portal-gtk
  ];

  boot.initrd.luks.devices.root = {
    device = "/dev/sda2";
    allowDiscards = true;
  };
  networking.hostName = "thorny";

  networking.wireless.interfaces = ["wlp6s0"];

  environment.systemPackages = with pkgs; [
    lm_sensors
    mesa
    nvme-cli
    smartmontools
    thornyStatus
  ];
  hardware.graphics.enable = true;
  hardware.enableRedistributableFirmware = true;
  hardware.system76.enableAll = true;

  # Allow thorny to build trainwreck's aarch64-linux system closure locally via
  # binfmt/QEMU when invoked directly on thorny, and allow other clients to use
  # thorny as an emulated aarch64-linux remote builder.
  boot.binfmt.emulatedSystems = ["aarch64-linux"];

  # Passwordless sudo for deploy-rs / remote rebuilds from trusted SSH keys.
  dotfiles.sudoNoPassword.enable = true;

  dotfiles.selfDeploy = {
    enable = true;
    serviceName = "dotfiles-thorny-self-deploy";
    stateDir = "/var/lib/dotfiles-thorny-self-deploy";
    requiredSystemUnits = [
      "sshd.service"
      "tailscaled.service"
      "nix-daemon.service"
      "NetworkManager.service"
    ];
    timer = {
      onBootSec = "45m";
      onUnitActiveSec = "2h";
      randomizedDelaySec = "15m";
    };
  };

  nix.settings = {
    # Thorny/thelio is intended to be a high-core-count remote builder. Allow
    # trusted SSH users to submit builds and let the local daemon use all CPUs.
    trusted-users = ["@wheel" "chris"];
    max-jobs = "auto";
    cores = 0;
    extra-platforms = ["aarch64-linux"];
    min-free = 20 * 1024 * 1024 * 1024;
    max-free = 100 * 1024 * 1024 * 1024;
  };

  services.fwupd.enable = true;

  systemd.tmpfiles.rules = [
    "d /var/lib/dotfiles-host-build-cache 0755 chris users - -"
    "d /var/lib/dotfiles-host-build-cache/results 0755 chris users - -"
    "d /var/lib/dotfiles-host-build-cache/logs 0755 chris users - -"
  ];

  systemd.services.dotfiles-host-build-cache = {
    description = "Keep current dotfiles host system builds realized on thorny";
    after = ["network-online.target"];
    wants = ["network-online.target"];
    serviceConfig = {
      Type = "oneshot";
      User = "chris";
      WorkingDirectory = "/var/lib/dotfiles-host-build-cache";
      ExecStart = lib.getExe dotfilesHostBuildCache;
      Nice = 10;
      IOSchedulingClass = "best-effort";
      IOSchedulingPriority = 6;
    };
  };

  systemd.timers.dotfiles-host-build-cache = {
    description = "Regularly build current dotfiles host systems on thorny";
    wantedBy = ["timers.target"];
    timerConfig = {
      OnBootSec = "30m";
      OnUnitActiveSec = "6h";
      Persistent = true;
      RandomizedDelaySec = "30m";
      Unit = "dotfiles-host-build-cache.service";
    };
  };

  # Thorny is a remote builder: displays may turn off and the session may lock,
  # but the machine itself should remain reachable for SSH and build jobs.
  services.logind.settings.Login.IdleAction = "ignore";
  systemd.targets = {
    sleep.enable = false;
    suspend.enable = false;
    hibernate.enable = false;
    hybrid-sleep.enable = false;
  };

  virtualisation.podman = {
    enable = true;
    dockerCompat = true;
    defaultNetwork.settings.dns_enabled = true;
  };

  users.users.chris.extraGroups = ["libvirtd" "podman"];

  system.stateVersion = "26.05";
  home-manager.users.chris = {lib, ...}: {
    home.stateVersion = "26.05";
    imports = [
      inputs.hm-modules.homeManagerModules.default
      inputs.hm-modules.homeManagerModules.t3code
      inputs.pip-chrome-extension.homeManagerModules.default
      inputs.hm-modules.homeManagerModules.ghostty-fix
    ];

    systemd.user.startServices = true;
    systemd.user.services = lib.listToAttrs (map (name:
      lib.nameValuePair name {
        Unit.RefuseManualStart = lib.mkForce true;
      }) [
      "hyprpaper"
      "hypridle"
      "hctl"
      "swaync"
      "network-manager-applet"
      "udiskie"
      "mako"
      "gammastep"
      "com.mitchellh.ghostty"
      "mega-cmd-server-init"
    ]);

    dotfiles.hyprland-workstation.enable = true;
    dotfiles.hyprland-workstation.terminal = "ghostty";
    # sccache + daily cleanup (nix user GC, cargo sweep); docker pruning is
    # not useful here (podman host, little container churn).
    dotfiles.devCache = {
      enable = true;
      docker.enable = false;
    };
    dotfiles.gui.swayidle.enable = false;
    dotfiles.gui.hyprland.waybar.enable = false;
    wayland.windowManager.hyprland.package = hyprlandPackage;
    dotfiles.gui.hyprland.overview = {
      enable = false;
      package = null;
    };

    dotfiles.hypridle.timeouts = {
      dim = 600;
      lock = 1800;
      dpms = 2700;
      suspend = 0;
      hibernate = 0;
    };

    programs.meganz.enable = true;
    programs.gh.enable = true;
    programs.signal.enable = false;
    programs.helium.enable = false;
    programs.helium.extension-simple-pip-helper.enable = false;

    dotfiles.shell.yazi.enable = true;
    programs.opencode.enable = true;
    services.network-manager-applet.enable = true;
    home.packages = [
      pkgs.claude-code
      (pkgs.callPackage ../../base-lib/packages/chatgpt-desktop.nix {})
    ];
  };
}
