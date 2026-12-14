{
  config,
  ...
}: {
  imports = [./chris-minimal.nix];

  config.programs.sway = {
    enable = false;
    wrapperFeatures.gtk = true;
  };

  config.home-manager.users."chris" = {...}: {
    _module.args = {inherit (config.age) secrets;};
  };
}
