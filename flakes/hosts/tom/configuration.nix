{
  inputs,
  pkgs,
  ...
}: {
  imports = [
    inputs.nixos-modules.nixosModules.common
    inputs.nixos-modules.nixosModules.sudoDeploy
    inputs.nixos-modules.nixosModules.selfDeploy
    inputs.nixos-modules.nixosModules.tailscale
    inputs.nixos-modules.nixosModules.useRemoteBuilds
    inputs.nixos-modules.nixosModules.users.chrisMinimal
    inputs.nixos-modules.nixosModules.homeAssistant
    inputs.nixos-hardware.nixosModules.system76
    ./hardware.nix
  ];

  # calibre-web 0.6.27 declares requests < 2.33, while nixpkgs currently
  # provides requests 2.33.1. Relax the upstream runtime metadata until nixpkgs
  # carries a compatible package fix.
  # Also clear flask-wtf's broken flag for wtforms < 3.3.0; upstream nixpkgs
  # reverted it in e97134b5f1 (builds fine with wtforms 3.2 and 3.3), which has
  # not reached nixos-unstable yet.
  nixpkgs.overlays = [
    (final: prev: {
      calibre-web =
        (prev.calibre-web.override {
          python3Packages = prev.python3Packages.overrideScope (_: pyPrev: {
            flask-wtf = pyPrev.flask-wtf.overrideAttrs (old: {
              meta = (old.meta or {}) // {broken = false;};
            });
          });
        }).overridePythonAttrs (old: {
          pythonRelaxDeps = (old.pythonRelaxDeps or []) ++ ["requests"];
        });
    })
  ];

  # nixpkgs removed postgresql_14 after its EOL. The Home Assistant cluster in
  # /var/lib/postgresql/14 stays on 14 until it is upgraded; see docs/tom.md.
  services.postgresql.package =
    inputs.nixpkgs-postgresql14.legacyPackages.${pkgs.stdenv.hostPlatform.system}.postgresql_14;

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  networking.hostName = "tom";
  networking.networkmanager.enable = false;
  time.timeZone = "America/New_York";
  services.timesyncd = {
    enable = true;
    servers = [
      "time.cloudflare.com"
      "time.google.com"
      "pool.ntp.org"
    ];
    fallbackServers = [
      "0.nixos.pool.ntp.org"
      "1.nixos.pool.ntp.org"
      "2.nixos.pool.ntp.org"
      "3.nixos.pool.ntp.org"
    ];
  };
  services.openssh = {
    enable = true;
    settings.PermitRootLogin = "no";
    settings.PasswordAuthentication = false;
  };
  system.stateVersion = "26.05";
  users.users.chris.extraGroups = ["calibre-web"];
  home-manager.users.chris = {...}: {
    home.stateVersion = "26.05";
    dotfiles.shell.enable = false;
    dotfiles.signing.enable = false;
  };

  # Passwordless sudo for deploy-rs
  dotfiles.sudoNoPassword.enable = true;

  dotfiles.selfDeploy = {
    enable = true;
    unitCheckTimeoutSec = 300;
    requiredSystemUnits = [
      "sshd.service"
      "tailscaled.service"
      "nix-daemon.service"
      "home-assistant.service"
      "postgresql.service"
      "calibre-web.service"
    ];
    timer = {
      onBootSec = "90m";
      onUnitActiveSec = "6h";
      randomizedDelaySec = "30m";
    };
  };

  services.calibre-web = {
    enable = true;

    openFirewall = true;
    listen.ip = "0.0.0.0";
    options.enableBookConversion = false;
    options.enableBookUploading = true;
  };
}
