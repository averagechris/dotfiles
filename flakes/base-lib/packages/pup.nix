{
  fetchurl,
  lib,
  stdenv,
}: let
  version = "3.0.1";

  assets = {
    aarch64-darwin = {
      platform = "Darwin_arm64";
      hash = "sha256-RpSgCA5rGIBb1mFvw0nwRjvs1L6E1sLHsZfp482iSQY=";
    };
    x86_64-darwin = {
      platform = "Darwin_x86_64";
      hash = "sha256-gSUfa/BkE5bJFyzlhsH+Wwx0Jb13PUSjBhzeam06W9o=";
    };
    aarch64-linux = {
      platform = "Linux_arm64";
      hash = "sha256-FHTJ1ro79m39T/zD8VXaORd/coQ56FV3vqmKYkNCEnA=";
    };
    x86_64-linux = {
      platform = "Linux_x86_64";
      hash = "sha256-gTx+TeyLmTSny7/cMfcgRmD8sw52CQKWFLdGlqUbVU8=";
    };
  };

  asset =
    assets.${stdenv.hostPlatform.system}
      or (throw "pup: unsupported system ${stdenv.hostPlatform.system}");
in
  stdenv.mkDerivation {
    pname = "pup";
    inherit version;

    src = fetchurl {
      url = "https://github.com/DataDog/pup/releases/download/v${version}/pup_${version}_${asset.platform}.tar.gz";
      inherit (asset) hash;
    };

    sourceRoot = ".";

    dontBuild = true;

    installPhase = ''
      runHook preInstall

      install -Dm755 pup "$out/bin/pup"
      install -Dm644 LICENSE "$out/share/doc/pup/LICENSE"
      install -Dm644 LICENSE-3rdparty.csv "$out/share/doc/pup/LICENSE-3rdparty.csv"
      install -Dm644 README.md "$out/share/doc/pup/README.md"

      runHook postInstall
    '';

    meta = {
      description = "Agent-ready CLI for Datadog's observability platform";
      homepage = "https://github.com/DataDog/pup";
      license = lib.licenses.asl20;
      mainProgram = "pup";
      platforms = builtins.attrNames assets;
      sourceProvenance = with lib.sourceTypes; [binaryNativeCode];
    };
  }
