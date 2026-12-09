{
  description = "Tom NixOS system configuration";

  inputs = {
    base-lib.url = "path:../../base-lib";
    nixpkgs.follows = "base-lib/nixpkgs";
    nixos-modules.url = "path:../../nixos-modules";
    hm-modules = {
      url = "path:../../hm-modules";
      inputs.base-lib.follows = "base-lib";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-utils.follows = "flake-utils";
      inputs.home-manager.follows = "home-manager";
      inputs.opencode.follows = "base-lib/opencode";
    };
    nixos-hardware.url = "github:NixOS/nixos-hardware/master";
    home-manager.follows = "base-lib/home-manager";
    flake-utils.follows = "base-lib/flake-utils";
    agenix.follows = "base-lib/agenix";
    deploy-rs.follows = "base-lib/deploy-rs";
    titlecase.follows = "base-lib/titlecase";
    starship-jj.follows = "hm-modules/starship-jj";
    # nixpkgs removed postgresql_14 after its EOL. Keep the existing
    # Home Assistant cluster on 14 until its data is upgraded.
    nixpkgs-postgresql14.url = "github:NixOS/nixpkgs/e4d4e5154c52da44a9e5a4895d270cffa1ecb6fc";
  };

  outputs = inputs @ {
    self,
    base-lib,
    ...
  }: let
    system = "x86_64-linux";
    inherit (base-lib) lib;
  in {
    nixosConfigurations.tom = lib.mkNixosHost {
      inherit system;
      hostPath = ./configuration.nix;
      extraInputs = inputs;
      # tom needs openssl-1.1.1w for home-assistant
      permittedInsecurePackages = ["openssl-1.1.1w"];
    };

    deploy.nodes.tom = lib.mkDeploy' self.nixosConfigurations.tom;
  };
}
