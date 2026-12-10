{
  config,
  pkgs,
  ...
}: {
  imports = [./chris-minimal.nix];

  config.programs.sway = {
    enable = false;
    wrapperFeatures.gtk = true;
  };

  config.programs.gnupg.agent = {
    enable = true;
    pinentryPackage = pkgs.pinentry-qt;
    settings = {
      "default-cache-ttl" = 604800;
      "max-cache-ttl" = 31536000;
    };
  };

  config.home-manager.users."chris" = {...}: {
    _module.args = {inherit (config.age) secrets;};
    programs.git.settings.commit.gpgsign = true;
  };
}
