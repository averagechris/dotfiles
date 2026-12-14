{
  inputs,
  pkgs,
  config,
  ...
}: let
  nixosConfig = config;
in {
  imports = [
    inputs.nixos-modules.nixosModules.common
    inputs.nixos-modules.nixosModules.tailscale
    inputs.nixos-modules.nixosModules.sudoDeploy
    inputs.nixos-modules.nixosModules.selfDeploy
    inputs.nixos-modules.nixosModules.users.chrisMinimal
    inputs.nixos-modules.nixosModules.isRemoteBuilder
    inputs.nixos-modules.nixosModules.useRemoteBuilds
    inputs.agenix.nixosModules.default
    inputs.disko.nixosModules.disko
    ./hardware.nix
    ./disko.nix
  ];

  # Boot configuration (systemd-boot for UEFI)
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  networking.hostName = "trainwreck";
  networking.networkmanager.enable = false;

  # Timezone
  time.timeZone = "America/New_York";

  # SSH server
  services.openssh = {
    enable = true;
    settings.PermitRootLogin = "no";
    settings.PasswordAuthentication = false;
  };

  # Passwordless sudo for deploy-rs
  dotfiles.sudoNoPassword.enable = true;

  dotfiles.selfDeploy = {
    enable = true;
    requiredSystemUnits = [
      "sshd.service"
      "tailscaled.service"
      "nix-daemon.service"
    ];
    timer = {
      onBootSec = "120m";
      onUnitActiveSec = "6h";
      randomizedDelaySec = "30m";
    };
  };

  # Agenix secrets
  age.secrets = {
    openrouter-api-key = {
      file = ../../../secrets/openrouter-api-key-personal.age;
      owner = "chris";
      group = "users";
      mode = "0400";
    };
  };

  environment.systemPackages = with pkgs; [
    htop
    tmux
    curl
    jq
  ];

  system.stateVersion = "26.05";

  home-manager.users.chris = {...}: {
    home.stateVersion = "26.05";

    imports = [inputs.hm-modules.homeManagerModules.default];

    # Keep the VPS profile narrow. The shared shell profile is workstation-oriented
    # and pulls in file-manager, media, and audio tooling that trainwreck does not
    # need for deploys, Caddy, self-deploy, or bot experimentation.
    dotfiles.shell.enable = false;
    dotfiles.signing.enable = false;

    programs.jujutsu.enable = true;
    dotfiles.jujutsu.workflowAliases.enable = false;
    programs.opencode.enable = true;
    dotfiles.opencode.openrouterApiKeyFile = nixosConfig.age.secrets.openrouter-api-key.path;
    programs.starship.enable = false;
  };
}
