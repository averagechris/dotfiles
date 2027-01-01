{
  lib,
  pkgs,
  ...
}: {
  services = {
    displayManager.sddm.enable = true;
    desktopManager.plasma6 = {
      enable = true;
      enableQt5Integration = false;
    };

    pipewire = {
      enable = true;
      alsa.enable = true;
      pulse.enable = true;
    };

    printing = {
      enable = true;
      # CUPS and Plasma can discover driverless network printers over DNS-SD.
      browsed.enable = false;
    };
    avahi = {
      enable = true;
      nssmdns4 = true;
    };
  };

  # Plasma 6 still reads kded5rc. Leave the Background Services toggle editable.
  environment.etc."xdg/kded5rc".text = ''
    [Module-geotimezoned]
    autoload=true
  '';

  # The Date & Time panel checks set-time and saves NTP even for zone changes.
  # The background service only needs set-timezone.
  security.polkit.extraConfig = ''
    polkit.addRule(function(action, subject) {
      if (!subject.local || !subject.active) return;
      if (action.id === "org.freedesktop.timedate1.set-timezone")
        return polkit.Result.YES;
      if (subject.user !== "tracy") return;
      if (action.id === "org.freedesktop.timedate1.set-time" ||
          action.id === "org.freedesktop.timedate1.set-ntp")
        return polkit.Result.AUTH_SELF_KEEP;
    });
  '';

  security.rtkit.enable = true;
  programs.kde-pim.enable = false;
  programs.firefox.enable = true;

  environment.plasma6.excludePackages = [pkgs.kdePackages.krdp];
  environment.systemPackages = with pkgs; [
    helium-bin
    libreoffice-qt
  ];

  xdg.mime.defaultApplications = lib.genAttrs [
    "x-scheme-handler/http"
    "x-scheme-handler/https"
    "text/html"
    "application/xhtml+xml"
  ] (_: ["helium.desktop" "firefox.desktop"]);
}
