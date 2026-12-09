# Package overrides shared by all hosts. Titlecase is handled directly in
# mkNixosHost/mkDarwinHost instead of here.
{
  inputs,
  nixpkgs,
  titlecase,
  opencode ? null,
}: {
  default = final: prev: {
    opencode =
      if opencode != null && builtins.hasAttr prev.stdenv.hostPlatform.system opencode.packages
      then let
        rev = opencode.shortRev or opencode.dirtyShortRev or "dirty";
        bun = final.callPackage ../packages/opencode-bun.nix {};
        node_modules = final.callPackage "${opencode}/nix/node_modules.nix" {inherit bun rev;};
      in
        (final.callPackage "${opencode}/nix/opencode.nix" {
          inherit bun node_modules;
        }).overrideAttrs (old: {
          # Drop when upstream preserves unknown model release dates.
          patches = (old.patches or []) ++ [../patches/opencode/show-models-without-release-date.patch];
        })
      else prev.opencode;

    pi-coding-agent = final.callPackage ../packages/pi-coding-agent.nix {};
    pi = final.pi-coding-agent;
    glaze-v7 = final.callPackage ../packages/glaze-v7.nix {};
    helium-bin = final.callPackage ../packages/helium-bin.nix {};
    notion-cli = final.callPackage ../packages/notion-cli.nix {};
    pup = final.callPackage ../packages/pup.nix {};
    sentry = final.callPackage ../packages/sentry.nix {};
    showboat = final.callPackage ../packages/showboat.nix {};
    rose-pine-gtk-modern = final.callPackage ../packages/rose-pine-gtk-modern.nix {};
  };
}
