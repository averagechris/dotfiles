{
  description = "Thorny NixOS system configuration";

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
      inputs.fleet.follows = "fleet";
      inputs.fleet-srht.follows = "fleet-srht";
    };
    nixos-hardware.url = "github:NixOS/nixos-hardware/master";
    home-manager.follows = "base-lib/home-manager";
    flake-utils.follows = "base-lib/flake-utils";
    systems.url = "github:nix-systems/default-linux";
    agenix.follows = "base-lib/agenix";
    deploy-rs.follows = "base-lib/deploy-rs";
    titlecase.follows = "base-lib/titlecase";
    starship-jj.follows = "hm-modules/starship-jj";
    gander.follows = "hm-modules/gander";
    fleet = {
      url = "github:averagechris/averagechris.github.io";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Fleet's publishing/build apps use this package internally; it is not
    # installed as a host CLI.
    fleet-srht = {
      url = "github:averagechris/srht";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.fleet.follows = "fleet";
    };
    hyprland = {
      # Match tater's pinned Hyprland so the shared workstation config and
      # portal behavior stay consistent between daily GUI machines.
      url = "github:hyprwm/Hyprland/0002f148c9a4fe421a9d33c0faa5528cdc411e62";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.systems.follows = "systems";
    };
    Hyprspace = {
      url = "github:KZDKM/Hyprspace";
      inputs.hyprland.follows = "hyprland";
      inputs.systems.follows = "systems";
    };
    hypridle = {
      url = "github:hyprwm/hypridle";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.systems.follows = "systems";
    };
    anyrun = {
      url = "github:anyrun-org/anyrun";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.systems.follows = "systems";
    };
    pip-chrome-extension = {
      url = "github:averagechris/pip-chrome-extension";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    hister = {
      url = "github:averagechris/hister";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    t3-code-nix = {
      url = "github:LisaScheers/t3-code-nix";
      inputs.home-manager.follows = "home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    memo = {
      url = "github:averagechris/memo/c7261dbd1db31f9947e2efc16e65cb43ed05389a";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    rdny.follows = "hm-modules/rdny";
    # Maintained ZeroClaw fork: isolated Telegram chats, bounded media processing,
    # Go transcription, Kagi search, Codex images, and scheduling. See zeroclaw.nix.
    zeroclaw = {
      url = "github:averagechris/zeroclaw/ff0c9b58eaec8e69049da424bdf93f7ae07d2397";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-utils.follows = "flake-utils";
    };
  };

  outputs = inputs @ {
    self,
    base-lib,
    nixpkgs,
    ...
  }: let
    system = "x86_64-linux";
    inherit (base-lib) lib;
    pkgs = nixpkgs.legacyPackages.${system};
    thornySystem = lib.mkNixosHost {
      inherit system;
      hostPath = ./configuration.nix;
      extraInputs = inputs;
    };
    cfg = thornySystem.config;
    hm = cfg.home-manager.users.chris;
    greetdCommand = cfg.services.greetd.settings.default_session.command or "";
    greetdHyprlandConfigPath =
      if greetdCommand != ""
      then pkgs.lib.last (pkgs.lib.splitString " " greetdCommand)
      else "";
  in {
    nixosConfigurations.thorny = thornySystem;

    deploy.nodes.thorny = lib.mkDeploy self.nixosConfigurations.thorny;

    checks.${system} = {
      thorny-morrowind-setup = pkgs.runCommand "thorny-morrowind-setup" {nativeBuildInputs = [pkgs.python3];} ''
        cp ${./morrowind-setup.py} morrowind-setup.py
        cp ${./morrowind-setup-test.py} morrowind-setup-test.py
        python3 -B morrowind-setup-test.py
        touch "$out"
      '';

      thorny-scheduling-config = let
        scheduling = import ./michi/scheduling-policy.nix {inherit (pkgs) lib;};
        inherit (scheduling) settings schedulingTools;
        owner = settings.risk_profiles.owner;
        guests = settings.risk_profiles.guests;
        invitationTools = [
          "memo"
          "memory_recall"
          "memory_store"
          "memory_forget"
          "reaction"
          "image_gen"
          "web_search_tool"
        ];
      in
        assert settings.scheduler.missed_run_policy == "review";
        assert settings.agents.guest_template.risk_profile == "guests";
        assert settings.agents.group_template.risk_profile == "guests";
        assert builtins.all
        (tool: builtins.elem tool owner.allowed_tools && builtins.elem tool owner.auto_approve)
        schedulingTools;
        assert builtins.all (tool: builtins.elem tool invitationTools) guests.allowed_tools;
        assert builtins.all (tool: builtins.elem tool invitationTools) guests.auto_approve;
        assert builtins.elem "shell" owner.allowed_tools;
          pkgs.runCommand "thorny-scheduling-config" {} ''
            mkdir -p "$out"
            echo 'scheduling and shell grants are owner-only' > "$out/result"
          '';

      thorny-personal-codex = let
        personal = import ./personal-codex.nix {
          inherit inputs;
          inherit (thornySystem) pkgs;
          ownerWorkspace = "/var/lib/zeroclaw-home/agents/owner/workspace";
        };
        expectedSkills = [
          "advisor-council"
          "conventional-commits"
          "epd-on-call"
          "how"
          "impactful-writing"
          "memo"
          "project-map"
          "rdny-browser"
          "review-queue"
          "rust-cargo"
          "teach"
          "technical-writing"
          "test-curation"
          "why"
        ];
        manifest = pkgs.writeText "thorny-codex-skills.json" (builtins.toJSON
          (pkgs.lib.mapAttrsToList (name: source: {
              destination = ".agents/skills/${name}";
              inherit source;
            })
            personal.skills));
      in
        assert builtins.attrNames personal.skills == expectedSkills;
          pkgs.runCommand "thorny-personal-codex" {
            nativeBuildInputs = [(pkgs.python3.withPackages (ps: [ps.pyyaml]))] ++ personal.packages;
          } ''
            python3 ${../../hm-modules/modules/opencode/tests/check-deployed-skills.py} ${manifest}
            memo --help > /dev/null
            showboat --help > /dev/null
            grep -Fq '## Coding models' ${personal.instructions}
            grep -Fq 'direnv exec <workdir> <command>' ${personal.instructions}
            grep -Fq -- '--store default' ${personal.instructions}
            if grep -Rq 'subagent-selection' ${personal.skills.how} ${personal.skills.why}; then
              echo "OpenCode agent selection leaked into Codex skills" >&2
              exit 1
            fi
            mkdir -p "$out"
            cp ${manifest} "$out/skills.json"
            cp ${personal.instructions} "$out/AGENTS.md"
          '';

      thorny-hyprland-greeter-config = lib.mkHyprlandConfigCheck {
        name = "thorny-hyprland-greeter-config";
        hyprlandPackage = cfg.programs.hyprland.package;
        configFile = greetdHyprlandConfigPath;
      };

      thorny-hyprland-home-config = lib.mkHyprlandConfigCheck {
        name = "thorny-hyprland-home-config";
        hyprlandPackage = hm.wayland.windowManager.hyprland.finalPackage;
        configFile = hm.xdg.configFile."hypr/hyprland.conf".source;
      };
    };
  };
}
