# OpenCode 2.0.26 declares bun@1.4.2. Bun 1.4.4 from nixpkgs fails to apply
# OpenCode's photon-node patch during `bun install`, so build OpenCode with
# the release it expects. Drop this when the OpenCode pin moves to a release
# that declares the nixpkgs Bun version.
{
  bun,
  fetchurl,
}:
bun.overrideAttrs (finalAttrs: old: {
  version = "1.4.2";
  __intentionallyOverridingVersion = true;
  passthru =
    old.passthru
    // {
      sources = let
        fetch = asset: hash:
          fetchurl {
            url = "https://github.com/oven-sh/bun/releases/download/bun-v${finalAttrs.version}/bun-${asset}.zip";
            inherit hash;
          };
      in {
        aarch64-darwin = fetch "darwin-aarch64" "sha256-kJh6OhbX21VtiGrD1VHnttPt8KHPQ6yu1iLoZ2vh0S8=";
        aarch64-linux = fetch "linux-aarch64" "sha256-VDKLvC2cjgyfiSxUTWbFeoO4QTnjSQnl7oF1jxrI/ac=";
        x86_64-linux = fetch "linux-x64-baseline" "sha256-xngEDxT+BEDrg503y9DOTAUaMtpygGrJfeamqra/co8=";
      };
    };
})
