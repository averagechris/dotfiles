{
  description = "Personal MacBook Pro Darwin configuration";

  inputs = {
    base-lib.url = "path:../../base-lib";
    nixpkgs.follows = "base-lib/nixpkgs";
    hm-modules = {
      url = "path:../../hm-modules";
      inputs.base-lib.follows = "base-lib";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-utils.follows = "flake-utils";
      inputs.home-manager.follows = "home-manager";
      inputs.opencode.follows = "base-lib/opencode";
      inputs.fleet.follows = "fleet";
    };
    darwin-modules.url = "path:../../darwin-modules";
    darwin.follows = "base-lib/darwin";
    home-manager.follows = "base-lib/home-manager";
    flake-utils.follows = "base-lib/flake-utils";
    agenix.follows = "base-lib/agenix";
    deploy-rs.follows = "base-lib/deploy-rs";
    titlecase.follows = "base-lib/titlecase";
    starship-jj.follows = "hm-modules/starship-jj";
    linear-cli.follows = "hm-modules/linear-cli";
    fleet = {
      url = "github:averagechris/averagechris.github.io";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    t3-code-nix = {
      url = "github:LisaScheers/t3-code-nix";
      inputs.home-manager.follows = "home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    memo = {
      url = "github:averagechris/memo";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = inputs @ {base-lib, ...}: {
    darwinConfigurations.taro = base-lib.lib.mkDarwinHost {
      system = "aarch64-darwin";
      hostPath = ./configuration.nix;
      extraInputs = inputs;
    };
  };
}
