{
  fetchFromGitHub,
  lib,
  rustPlatform,
}:
# Keep the per-artifact age filter used by dev-cache after nixpkgs removed cargo-sweep.
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "cargo-sweep";
  version = "0.8.0";

  src = fetchFromGitHub {
    owner = "holmgr";
    repo = "cargo-sweep";
    tag = "v${finalAttrs.version}";
    hash = "sha256-/a7quBIX3gr9vVwQfDHdfkt4Xt7UYpjMNiyqivhOvBQ=";
  };
  cargoHash = "sha256-6J512mezcMn82z7qN+ppy66v4tzqMFyqDXU6H9+xyaQ=";

  patches = [./cargo-sweep.patch];

  # dev-cache uses the time filter. Upstream's size filter only knows the old layout.
  postPatch = ''
    substituteInPlace tests/integration.rs \
      --replace-fail '&["--maxsize", "0"],' "" \
      --replace-fail '"--maxsize", "0", "-r"' '"--time", "0", "-r"'
  '';

  checkFlags = [
    # These tests require rustup or a build without --target.
    "--skip=check_toolchain_listing_on_multiple_projects"
    "--skip=empty_project_output"
  ];

  meta = {
    homepage = "https://github.com/holmgr/cargo-sweep";
    license = lib.licenses.mit;
    mainProgram = "cargo-sweep";
  };
})
