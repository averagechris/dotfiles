{bloodReleases}: let
  version = "0.0.26";
  release = bloodReleases.${version};
in
  if builtins.compareVersions version release.oldestPin < 0
  then throw "Blood ${version} is below the security floor ${release.oldestPin}. Review the new release and run update-flakes before switching."
  else
    release.override {
      updateHint = "run update-flakes in dotfiles and rebuild your system";
    }
