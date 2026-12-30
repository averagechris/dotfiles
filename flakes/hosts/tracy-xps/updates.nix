{pkgs, ...}: let
  ready = "/run/tracy-xps-update-ready";
in {
  system.autoUpgrade = {
    enable = true;
    flake = "github:averagechris/dotfiles/main#tracy-xps";
    upgrade = false;
    operation = "boot";
    dates = "*-*-* 00/6:00:00";
    randomizedDelaySec = "15min";
    flags = ["--max-jobs" "1" "--cores" "2"];
  };

  systemd.services.nixos-upgrade = {
    unitConfig.ConditionACPower = true;
    serviceConfig.Nice = 19;
    # Only a successful bootloader update should prompt for a restart.
    postStart = ''
      next=$(readlink -f /nix/var/nix/profiles/system)
      if [ "$next" = "$(readlink -f /run/current-system)" ]; then
        rm -f ${ready}
      elif [ "$next" != "$(cat ${ready} 2>/dev/null || true)" ]; then
        echo "$next" > ${ready}
      fi
    '';
  };

  # Run on the session bus, including when the update finished before login.
  systemd.user.paths.tracy-xps-update = {
    wantedBy = ["graphical-session.target"];
    partOf = ["graphical-session.target"];
    pathConfig.PathChanged = ready;
  };
  systemd.user.services.tracy-xps-update = {
    wantedBy = ["graphical-session.target"];
    unitConfig.ConditionPathExists = ready;
    partOf = ["graphical-session.target"];
    # Let Plasma start while we wait for its notification applet.
    serviceConfig.Type = "exec";
    script = ''
      ${pkgs.glib.bin}/bin/gdbus wait --session --timeout 30 org.freedesktop.Notifications
      ${pkgs.libnotify}/bin/notify-send --app-name="Software Updates" \
        --icon=system-software-update "Update ready" \
        "Save your work and restart when convenient to finish installing the update."
    '';
  };
}
