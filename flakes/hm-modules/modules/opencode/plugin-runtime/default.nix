{buildNpmPackage}:
buildNpmPackage {
  pname = "dotfiles-opencode-plugin-runtime";
  version = "2.0.26";
  src = ./.;
  npmDepsHash = "sha256-Afbzc+cIHkCVpTovwxzSJPU5Qmv/6Hq2HbH6FB0tJco=";
  dontNpmBuild = true;
  installPhase = ''
    runHook preInstall
    mkdir -p "$out"
    cp -R node_modules "$out/"
    runHook postInstall
  '';
}
