{buildNpmPackage}:
buildNpmPackage {
  pname = "dotfiles-opencode-plugin-runtime";
  version = "2.0.26";
  src = ./.;
  npmDepsHash = "sha256-AfhChG4Kqmc662u1sCTb55jZR1ubzr2ieblFaubAUU8=";
  dontNpmBuild = true;
  installPhase = ''
    runHook preInstall
    mkdir -p "$out"
    cp -R node_modules "$out/"
    runHook postInstall
  '';
}
