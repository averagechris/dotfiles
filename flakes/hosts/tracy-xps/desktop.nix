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

  security.rtkit.enable = true;
  programs.kde-pim.enable = false;
  programs.firefox.enable = true;

  environment.plasma6.excludePackages = with pkgs.kdePackages; [discover krdp];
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
