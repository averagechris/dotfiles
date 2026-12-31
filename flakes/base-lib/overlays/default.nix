# Package overrides shared by all hosts. Titlecase is handled directly in
# mkNixosHost/mkDarwinHost instead of here.
{
  inputs,
  nixpkgs,
  titlecase,
  opencode ? null,
}: {
  default = final: prev: {
    # Clang 23 rejects the bundled Cairo image slots passed to its void ** API.
    # Drop once nixpkgs updates WezTerm or fixes the Darwin build.
    wezterm =
      if prev.stdenv.hostPlatform.isDarwin && prev.wezterm.version == "0-unstable-2026-12-21"
      then
        prev.wezterm.overrideAttrs (old: {
          postPatch =
            (old.postPatch or "")
            + ''
              substituteInPlace deps/cairo/cairo/src/cairo-image-source.c \
                --replace-fail 'static pixman_image_t *__pixman_' 'static void *__pixman_'
            '';
        })
      else prev.wezterm;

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

    blood = import ../packages/blood.nix {
      inherit (inputs.blood-nix.overlays.default final prev) bloodReleases;
    };
    glaze-v7 = final.callPackage ../packages/glaze-v7.nix {};
    helium-bin = final.callPackage ../packages/helium-bin.nix {};
    notion-cli = final.callPackage ../packages/notion-cli.nix {};
    pup = final.callPackage ../packages/pup.nix {};
    sentry = final.callPackage ../packages/sentry.nix {};
    rose-pine-gtk-modern = final.callPackage ../packages/rose-pine-gtk-modern.nix {};
  };
}
