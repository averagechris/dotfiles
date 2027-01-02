{
  inputs,
  lib,
  pkgs,
  ...
}: {
  imports = [
    inputs.nixos-modules.nixosModules.common
    inputs.nixos-hardware.nixosModules.dell-xps-13-9310
    ./hardware.nix
    ./desktop.nix
    ./updates.nix
  ];

  boot.initrd.luks.devices.root.device = "/dev/nvme0n1p2";

  # Both label renderers can trace the text they draw, including revealed input.
  nixpkgs.overlays = [
    (_: prev: {
      plymouth = prev.plymouth.overrideAttrs (old: {
        mesonFlags = old.mesonFlags ++ ["-Dtracing=false"];
        patches = (old.patches or []) ++ [./plymouth-f2.patch];
      });
      kdePackages = prev.kdePackages.overrideScope (_: kde: {
        breeze-plymouth = kde.breeze-plymouth.overrideAttrs (old: {
          patches = (old.patches or []) ++ [./breeze-reveal.patch];
        });
      });
    })
  ];
  boot.plymouth = {
    enable = true;
    theme = "breeze";
  };
  boot.kernelParams = ["quiet"];
  boot.loader = {
    systemd-boot.enable = true;
    systemd-boot.consoleMode = "0";
    systemd-boot.configurationLimit = 5;
    efi.canTouchEfiVariables = true;
  };

  networking.hostName = "tracy-xps";
  networking.networkmanager.enable = true;
  time.timeZone = null; # Let systemd-timedated manage /etc/localtime.
  # Plasma needs a current zone after NixOS removes the old managed symlink.
  # L only fills a missing link, preserving later automatic and manual choices.
  systemd.tmpfiles.rules = ["L /etc/localtime - - - - /etc/zoneinfo/America/New_York"];
  system.stateVersion = "24.11";

  # Never reconnect the previous installation before local enrollment.
  services.tailscale.enable = true;
  networking.networkmanager.unmanaged = ["tailscale0"];
  systemd.services.tailscaled.unitConfig.ConditionPathExists = "/var/lib/tracy-support/enabled";

  # Keep the existing local administrator and password across the in-place upgrade.
  programs.zsh.enable = true;
  users.users.chris = {
    isNormalUser = true;
    uid = 1000;
    extraGroups = ["wheel" "networkmanager"];
    shell = pkgs.zsh;
  };
  users.users.tracy = {
    isNormalUser = true;
    uid = 1100;
    extraGroups = ["networkmanager"];
    packages = [pkgs.signal-desktop];
  };

  # The 2-in-1 has a 27c6:532d reader, unsupported by the clamshell driver.
  services.fprintd.enable = lib.mkForce false;
  hardware.sensor.iio.enable = true;
  hardware.bluetooth.enable = true;
  hardware.graphics.enable = true;
  hardware.intelgpu.vaapiDriver = "intel-media-driver";
  zramSwap.enable = true;
}
