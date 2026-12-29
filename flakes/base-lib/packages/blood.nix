{
  autoPatchelfHook,
  clang,
  fetchFromGitHub,
  fetchurl,
  lib,
  makeWrapper,
  stdenvNoCC,
}: let
  version = "0.0.26";
  grammarSource = fetchFromGitHub {
    owner = "anomalyco";
    repo = "blood";
    tag = "v${version}";
    hash = "sha256-HQdj0UvUekbx+k2jWiTTFpbZkV0RNyBfunzKDUxFvcw=";
  };
  assets = {
    aarch64-darwin = {
      platform = "macos-arm64";
      hash = "sha256-0FepiXMal11o2jIqXO5Ua3Lf9aBVOumn3wvzzb4r8Cg=";
    };
    x86_64-linux = {
      platform = "linux-x86_64";
      hash = "sha256-SNhVlUCDERKuNdVpnbmQ7sUXZWbu6OOsKVBf005iweY=";
    };
  };
  inherit (stdenvNoCC.hostPlatform) system isLinux;
  asset = assets.${system} or (throw "blood: unsupported system ${system}");
  cc =
    if isLinux
    then "${clang}/bin/clang"
    else "/usr/bin/clang";
in
  stdenvNoCC.mkDerivation {
    pname = "blood";
    inherit version;
    passthru = {inherit grammarSource;};
    src = fetchurl {
      url = "https://github.com/anomalyco/blood/releases/download/v${version}/blood-${version}-${asset.platform}.tar.gz";
      inherit (asset) hash;
    };

    sourceRoot = ".";
    nativeBuildInputs = [makeWrapper] ++ lib.optional isLinux autoPatchelfHook;
    dontBuild = true;
    dontStrip = true;

    # Blood locates its precompiled standard library and guides beside the executable.
    installPhase = ''
      runHook preInstall
      mkdir -p "$out/libexec/blood" "$out/bin"
      mv blood blood-dev std-store share LICENSE *.txt *.md "$out/libexec/blood/"
      for program in blood blood-dev; do
        makeWrapper "$out/libexec/blood/$program" "$out/bin/$program" \
          --set-default BLOOD_CC ${cc} \
          --set-default BLOOD_TOOLCHAIN_AUTO 0
      done
      runHook postInstall
    '';

    meta = {
      description = "Blood compiler, standard library and language server";
      homepage = "https://github.com/anomalyco/blood";
      license = lib.licenses.mit;
      mainProgram = "blood";
      platforms = builtins.attrNames assets;
      sourceProvenance = [lib.sourceTypes.binaryNativeCode];
    };
  }
