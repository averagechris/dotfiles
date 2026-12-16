{buildNpmPackage}:
buildNpmPackage {
  pname = "dotfiles-opencode-plugin-runtime";
  version = "2.0.26";
  src = ./.;
  npmDepsHash = "sha256-epjgtoR8IqjR4y5Wcdc2WQ/dVtSm/wa1I8ZNscttVsk=";
  dontNpmBuild = true;
  installPhase = ''
    runHook preInstall
    mkdir -p "$out"
    cp -R node_modules "$out/"
    runHook postInstall
  '';
}
