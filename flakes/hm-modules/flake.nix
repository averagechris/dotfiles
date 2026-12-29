{
  description = "Home-manager modules for dotfiles";

  inputs = {
    base-lib.url = "path:../base-lib";
    nixpkgs.follows = "base-lib/nixpkgs";
    flake-utils.follows = "base-lib/flake-utils";
    home-manager.follows = "base-lib/home-manager";
    starship-jj = {
      url = "github:averagechris/starship-jj";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-utils.follows = "flake-utils";
      inputs.systems.follows = "flake-utils/systems";
      inputs.fleet.follows = "fleet-cli";
    };
    linear-cli = {
      url = "github:averagechris/linear-cli";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-utils.follows = "flake-utils";
      inputs.fleet.follows = "fleet-cli";
    };
    fleet-cli = {
      url = "github:averagechris/fleet";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-utils.follows = "flake-utils";
    };
    rdny = {
      url = "github:averagechris/rdny";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.fleet.follows = "fleet-cli";
    };
    opencode.follows = "base-lib/opencode";
  };

  outputs = inputs @ {
    nixpkgs,
    flake-utils,
    home-manager,
    base-lib,
    ...
  }:
    {
      homeManagerModules = {
        default = ./modules/default.nix;
        agentSkills = ./modules/agent-skills.nix;
        blood = ./modules/blood.nix;
        codex = ./modules/codex;
        shell = ./modules/shell.nix;
        helix = ./modules/helix/default.nix;
        opencode = ./modules/opencode/default.nix;
        granola = ./modules/granola.nix;
        rdny = ./modules/rdny.nix;
        t3code = ./modules/t3code.nix;
        linearCli = ./modules/linear-cli;
        ghostty-fix = ./modules/ghostty-fix.nix;

        meganz = ./modules/meganz.nix;
        gui = {
          default = ./modules/gui/default.nix;
          alacritty = ./modules/gui/alacritty.nix;
          cosmicPortalWorkarounds = ./modules/gui/cosmic-portal-workarounds.nix;
          firefox = ./modules/gui/firefox.nix;
          kitty = ./modules/gui/kitty.nix;
          zed = ./modules/gui/zed.nix;
          zoom = ./modules/gui/zoom.nix;
          linux_desktop = ./modules/gui/linux_desktop.nix;
          hyprland = ./modules/gui/hyprland/default.nix;
          wezterm = ./modules/gui/wezterm/default.nix;
          ghostty = ./modules/gui/ghostty/default.nix;
        };
        shellModules = {
          calibre-utils = ./modules/shell-modules/calibre-utils.nix;
          fzf = ./modules/shell-modules/fzf.nix;
          lazygit = ./modules/shell-modules/lazygit.nix;
          less = ./modules/shell-modules/less.nix;
          pipx = ./modules/shell-modules/pipx.nix;
          ranger = ./modules/shell-modules/ranger.nix;
          shell_extras = ./modules/shell-modules/shell_extras.nix;
          yazi = ./modules/shell-modules/yazi.nix;
          zsh = ./modules/shell-modules/zsh.nix;
        };
        git = ./modules/git/default.nix;
        gitui = ./modules/gitui/default.nix;
        helixTerminalTools = ./modules/helix-terminal-tools/default.nix;
        helixYaziIntegration = ./modules/helix-yazi-integration/default.nix;
        jujutsu = ./modules/jujutsu/default.nix;
        neovim = ./modules/neovim/default.nix;
        zellij = ./modules/zellij/default.nix;
      };
    }
    // flake-utils.lib.eachDefaultSystem (system: let
      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfree = true;
        overlays = [
          (final: prev: let
            inherit (prev.stdenv.hostPlatform) system;
            opencodeInput = inputs.opencode;
            rev = opencodeInput.shortRev or opencodeInput.dirtyShortRev or "dirty";
            bun = final.callPackage ../base-lib/packages/opencode-bun.nix {};
            node_modules = final.callPackage "${opencodeInput}/nix/node_modules.nix" {inherit bun rev;};
          in {
            titlecase = base-lib.inputs.titlecase.packages.${system}.default;
            helium-bin = final.callPackage ../base-lib/packages/helium-bin.nix {};
            notion-cli = final.callPackage ../base-lib/packages/notion-cli.nix {};
            rose-pine-gtk-modern = final.callPackage ../base-lib/packages/rose-pine-gtk-modern.nix {};
            opencode = final.callPackage "${opencodeInput}/nix/opencode.nix" {
              inherit bun node_modules;
            };
          })
        ];
      };
      inherit (pkgs.stdenv.hostPlatform) isLinux;
      # Provide dotfiles_lib that modules expect (normally provided by base-lib)
      dotfiles_lib = {
        options = with nixpkgs.lib; {
          mkDefaultEnabledOption = description:
            mkOption {
              type = types.bool;
              default = true;
              example = false;
              inherit description;
            };
        };
      };
      opencodePluginRuntime = pkgs.callPackage ./modules/opencode/plugin-runtime {};
    in {
      checks = {
        codex-module = import ./modules/codex/check.nix {inherit pkgs home-manager;};
        agent-skills-directory-source = let
          testConfig = home-manager.lib.homeManagerConfiguration {
            inherit pkgs;
            modules = [
              ./modules/agent-skills.nix
              {
                home.username = "test";
                home.homeDirectory = "/tmp/test-home";
                home.stateVersion = "26.05";
                programs.opencode.enable = true;
                programs.opencode.package = pkgs.hello;
                dotfiles.agentSkills.directory-fixture = {
                  source = ./tests/agent-skills/directory-skill;
                  patches = [./tests/agent-skills/description.patch];
                  extraText = "Appended fixture guidance.";
                };
              }
            ];
          };
          rendered = testConfig.config.xdg.configFile."opencode/skills/directory-fixture".source;
        in
          pkgs.runCommand "agent-skills-directory-source" {} ''
            test -f "${rendered}/SKILL.md"
            test -f "${rendered}/references/companion.md"
            grep -Fqx 'description: Patched fixture description.' "${rendered}/SKILL.md"
            grep -Fqx 'Appended fixture guidance.' "${rendered}/SKILL.md"
            grep -Fqx 'Companion content remains unchanged.' "${rendered}/references/companion.md"
            mkdir "$out"
          '';

        rose-pine-gtk-modern-layout = let
          theme = pkgs.rose-pine-gtk-modern;
          closure = pkgs.closureInfo {rootPaths = [theme];};
        in
          pkgs.runCommand "rose-pine-gtk-modern-layout" {} ''
            for variant in rose-pine rose-pine-dawn rose-pine-moon; do
              test -f "${theme}/share/themes/$variant/gtk-3.0/gtk.css"
              test -f "${theme}/share/themes/$variant/gtk-3.0/gtk-dark.css"
              test -f "${theme}/share/themes/$variant/gtk-3.0/gtk.gresource"
              test -f "${theme}/share/themes/$variant/gtk-4.0/gtk.css"
              test -f "${theme}/share/themes/$variant/gtk-4.0/gtk-dark.css"

              if test -e "${theme}/share/themes/$variant/gtk-2.0"; then
                echo "GTK 2 theme path found for $variant" >&2
                exit 1
              fi
            done

            # Check the complete runtime closure, not just the package's direct
            # references. Theme-only output must not retain GTK 2 or Murrine.
            if grep -Eiq -- '-(gtk2|gtk\+?-?2|[^/]*murrine)' "${closure}/store-paths"; then
              echo "GTK 2 or Murrine found in Rosé Pine runtime closure:" >&2
              grep -Ei -- '-(gtk2|gtk\+?-?2|[^/]*murrine)' "${closure}/store-paths" >&2
              exit 1
            fi
            touch "$out"
          '';

        rose-pine-gtk-modern-home-manager =
          if isLinux
          then let
            theme = pkgs.rose-pine-gtk-modern;
            themedConfig = home-manager.lib.homeManagerConfiguration {
              inherit pkgs;
              modules = [
                ./modules/gui/theming/default.nix
                {
                  home.username = "test";
                  home.homeDirectory = "/tmp/test-home";
                  home.stateVersion = "26.05";
                  dotfiles.theming.enable = true;
                }
              ];
            };
          in
            assert themedConfig.config.gtk.gtk2.enable == false;
            assert themedConfig.config.gtk.gtk3.theme.name == "rose-pine-moon";
            assert themedConfig.config.gtk.gtk4.theme.name == "rose-pine-moon";
            assert themedConfig.config.gtk.gtk3.theme.package.outPath == theme.outPath;
            assert themedConfig.config.gtk.gtk4.theme.package.outPath == theme.outPath;
              pkgs.runCommand "rose-pine-gtk-modern-home-manager" {} ''
                touch "$out"
              ''
          else
            pkgs.runCommand "rose-pine-gtk-modern-home-manager-skipped" {} ''
              touch "$out"
            '';

        # Test that modules can be imported and evaluated with home-manager
        # This forces evaluation of the home-manager configuration, catching any
        # module syntax errors, missing imports, or type mismatches.
        # Only runs on Linux since many GUI modules (waybar, etc.) are Linux-only.
        modules-eval =
          if isLinux
          then let
            testConfig = home-manager.lib.homeManagerConfiguration {
              inherit pkgs;
              extraSpecialArgs = {
                inherit dotfiles_lib inputs system;
                sshKeys = inputs.base-lib.sshKeys;
                # Provide empty secrets for modules that optionally use agenix secrets
                secrets = {};
              };
              modules = [
                ./modules/default.nix
                {
                  home.username = "test";
                  home.homeDirectory = "/tmp/test-home";
                  home.stateVersion = "26.05";
                }
              ];
            };
          in
            # Force evaluation of the activation package to catch errors
            pkgs.runCommand "hm-modules-eval-test" {} ''
              # Reference the activation package to force evaluation
              echo "Testing home-manager module evaluation..."
              echo "Activation package: ${testConfig.activationPackage}"
              mkdir -p $out
              touch $out/success
            ''
          else
            # On non-Linux systems, just verify the flake structure is valid
            pkgs.runCommand "hm-modules-structure-test" {} ''
              echo "Home-manager modules structure check passed (full eval skipped on non-Linux)"
              mkdir -p $out
              touch $out/success
            '';

        opencode-agent-routing = let
          inherit (pkgs) lib;
          settings = import ./modules/opencode/settings.nix {
            inherit lib pkgs;
            managedJjWorkspaceExternalDirectories = {};
          };
          agents = import ./modules/opencode/primary-agents.nix {
            agentSelectionPolicy = builtins.readFile ./modules/opencode/agent-selection-policy.md;
            agentSelectionTable = builtins.readFile ./modules/opencode/agent-selection-table.md;
            runtimeNote = "test runtime";
          };
          agentSelectionPolicy = builtins.readFile ./modules/opencode/agent-selection-policy.md;
          buildPrompt = agents.build;
          orchestratorPrompt = agents.orchestrator;
          minionPrompt = agents.minion;
          delegatedPrompts = with agents; [build minion tiny luna wise opus];
          codingPrompts = delegatedPrompts ++ [orchestratorPrompt];
          blockAfter = marker: terminator: prompt:
            builtins.head (lib.splitString terminator (builtins.elemAt (lib.splitString marker prompt) 1));
          permissions = blockAfter "permissions:\n" "\n---";
          taskPermissions = permissions;
          bashPermissions = blockAfter "  # Rules are evaluated" "\n  - action: skill";
          buildBashPermissions = bashPermissions buildPrompt;
          permissionRules = lib.filter (rule: rule != null) (
            map (chunk: let
              lines = lib.splitString "\n" chunk;
              resource = builtins.match ''[ ]*resource: "([^"]+)"'' (builtins.elemAt lines 0);
              effect = builtins.match ''[ ]*effect: (allow|ask|deny)'' (builtins.elemAt lines 1);
            in
              if resource == null || effect == null
              then null
              else {
                pattern = builtins.elemAt resource 0;
                action = builtins.elemAt effect 0;
              }) (lib.tail (lib.splitString "- action: shell\n" buildBashPermissions))
          );
          globMatches = pattern: command: let
            regex = lib.replaceStrings ["\\*" "\\?"] [".*" "."] (lib.escapeRegex pattern);
          in
            builtins.match regex command != null;
          permissionFor = command:
            lib.foldl' (
              action: rule:
                if globMatches rule.pattern command
                then rule.action
                else action
            )
            null
            permissionRules;
          deletionCases = [
            {
              command = "rm -rf build";
              expected = "allow";
            }
            {
              command = "rm -rf /tmp/cache";
              expected = "allow";
            }
            {
              command = "rm -rf /var/log/example";
              expected = "allow";
            }
            {
              command = "rm -rf .";
              expected = "deny";
            }
            {
              command = "rm -rf ../child";
              expected = "deny";
            }
            {
              command = "rm -rf /";
              expected = "deny";
            }
            {
              command = "rm -rf //";
              expected = "deny";
            }
            {
              command = "rm -rf ///";
              expected = "deny";
            }
            {
              command = "rm -rf .//";
              expected = "deny";
            }
            {
              command = "rm -rf ~";
              expected = "deny";
            }
            {
              command = "rm -rf ~/cache";
              expected = "deny";
            }
            {
              command = "rm -rf $HOME/Library";
              expected = "deny";
            }
            {
              command = "rm -rf /Users/chris/Downloads";
              expected = "deny";
            }
            {
              command = "rm -rf /home/chris/Downloads";
              expected = "deny";
            }
            {
              command = "rm -rf cache /Users/chris";
              expected = "deny";
            }
            {
              command = "rm -rf cache ///";
              expected = "deny";
            }
            {
              command = "rm -rf cache .//";
              expected = "deny";
            }
            {
              command = "rm -fr cache $HOME/.cache";
              expected = "deny";
            }
            {
              command = "rm -r cache /home/chris/";
              expected = "deny";
            }
            {
              command = "ssh example.invalid";
              expected = "allow";
            }
            {
              command = "chmod 600 file";
              expected = "allow";
            }
            {
              command = "kubectl delete pod example";
              expected = "allow";
            }
            {
              command = "jj push";
              expected = "allow";
            }
          ];
          nestedDelegationPolicy = blockAfter "## Nested delegation\n\n" "\n## Review routing" agentSelectionPolicy;
          jjSkillRouting = blockAfter "## Jujutsu skill routing\n\n" "\n\n    Do not copy command manuals" orchestratorPrompt;
          frontmatter = blockAfter "---\n" "\n---";
          expectedAgentModels = {
            tiny = "openrouter/~openai/gpt-luna-latest#low";
            luna = "openrouter/~openai/gpt-luna-latest#high";
            minion = "openrouter/~openai/gpt-sol-latest#low";
            wise = "openrouter/~anthropic/claude-fable-latest#high";
            opus = "openrouter/anthropic/claude-opus-5.5#high";
          };
          unpinnedAgentPrompts = with agents; [build orchestrator plan];
        in
          assert settings.default_agent == "build";
          assert settings.experimental.subagent_depth == 2;
          assert settings.agents.explore.model == "openrouter/~openai/gpt-luna-latest#medium";
          assert settings.compaction
          == {
            auto = true;
            buffer = 20000;
            keep.tokens = 15000;
          };
          assert settings.warming == false;
          assert let
            models = settings.providers.openrouter.models;
            expected = [
              "~openai/gpt-sol-latest"
              "~openai/gpt-astra-latest"
              "openai/gpt-6.3-astra"
              "~openai/gpt-luna-latest"
              "~anthropic/claude-fable-latest"
              "anthropic/claude-opus-5.5"
              "openai/gpt-5.6-sol"
              "openai/gpt-5.6-luna"
              "anthropic/claude-fable-5.1"
            ];
            thresholdFor = model:
              lib.min
              (model.limit.input - settings.compaction.buffer)
              (1000000 - lib.max 128000 settings.compaction.buffer);
          in
            lib.all (id:
              models.${id}
              == {
                limit.input = 370000;
                compaction.mode = "local";
              }
              && thresholdFor models.${id} == 350000
              && 230000 < thresholdFor models.${id})
            expected;
          assert lib.all (name: lib.hasInfix "model: ${expectedAgentModels.${name}}\n" (frontmatter agents.${name})) (builtins.attrNames expectedAgentModels);
          assert lib.all (prompt: !(lib.hasInfix "model:" (frontmatter prompt))) unpinnedAgentPrompts;
          assert lib.hasInfix "Use the `advisor-council` skill" buildPrompt;
          # Build can delegate scoped work.
          assert lib.hasInfix ''resource: "minion"'' (taskPermissions buildPrompt);
          assert lib.hasInfix ''resource: "wise"'' (taskPermissions buildPrompt);
          assert lib.hasInfix ''resource: "opus"'' (taskPermissions buildPrompt);
          # Minion may only hand off research (explore) and mechanics (tiny);
          # the exact block keeps every other agent, including upstream
          # built-ins, behind the deny-all default.
          assert lib.hasInfix ''resource: "explore"'' (taskPermissions minionPrompt);
          assert lib.hasInfix ''resource: "tiny"'' (taskPermissions minionPrompt);
          assert !(lib.hasInfix ''resource: "build"'' (taskPermissions minionPrompt));
          # Situational delegation instructions belong to the orchestrator's
          # handoff policy, not any delegated-agent prompt. Compare the shared
          # policy section instead of pinning the test to individual sentences.
          assert lib.hasInfix nestedDelegationPolicy orchestratorPrompt;
          assert lib.all (prompt: !(lib.hasInfix nestedDelegationPolicy prompt)) delegatedPrompts;
          assert lib.all (skill: lib.hasInfix "`${skill}`" jjSkillRouting) [
            "jj-change-management"
            "jj-conflict-resolution"
            "jj-repo-workflow"
            "bay-workspaces"
            "suremac-jj-pr"
          ];
          assert lib.all (owner: lib.hasInfix owner jjSkillRouting) [
            "Local change shaping"
            "Conflict resolution"
            "Lint, sync, push, or ship"
            "Repository acquisition or isolated checkouts"
            "GitHub PR work on suremac"
          ];
          assert lib.hasInfix "exact Bay workspace path" orchestratorPrompt;
          assert lib.all (prompt: !(lib.hasInfix "## Jujutsu skill routing" prompt)) delegatedPrompts;
          # All coding agents share the same open-by-default bash policy.
          # With no opencode-specific override, `opencode run` remains allowed;
          # discouraging it is solely handoff guidance in the policy above.
          assert lib.all (prompt: bashPermissions prompt == buildBashPermissions) codingPrompts;
          assert lib.hasInfix ''resource: "*"'' buildBashPermissions;
          assert !(lib.hasInfix ''effect: ask'' buildBashPermissions);
          assert !(lib.hasInfix ''"opencode run'' buildBashPermissions);
          assert lib.hasInfix ''resource: "rm -rf /"'' buildBashPermissions;
          assert lib.hasInfix ''resource: "rm -rf /Users/chris/*"'' buildBashPermissions;
          assert lib.hasInfix ''resource: "rm -rf /home/chris/*"'' buildBashPermissions;
          assert lib.all (prompt: !(lib.hasInfix "permission:" prompt) && !(lib.hasInfix "variant:" prompt) && !(lib.hasInfix "- action: bash" prompt) && !(lib.hasInfix "- action: task" prompt)) (codingPrompts ++ [agents.plan]);
          # Exercise representative commands against the generated ordered
          # rules, including later overrides and multi-operand guardrails.
          assert lib.all (case: permissionFor case.command == case.expected) deletionCases;
            pkgs.runCommand "opencode-agent-routing-test" {} ''
              mkdir -p $out
              touch $out/success
            '';

        opencode-v2-plugin-contract =
          pkgs.runCommand "opencode-v2-plugin-contract" {
            nativeBuildInputs = [pkgs.nodejs];
          } ''
            node ${./modules/opencode/tests/plugin-v2-contract.mjs} \
              ${./modules/opencode/plugins/dotfiles-direnv.js} \
              ${./modules/opencode/plugins/dotfiles-rust-cache.js}
            mkdir -p "$out"
          '';

        opencode-bay-worktrees-contract =
          pkgs.runCommand "opencode-bay-worktrees-contract" {
            nativeBuildInputs = [pkgs.nodejs];
          } ''
            node ${./modules/opencode/tests/bay-worktrees-contract.mjs} \
              ${./modules/opencode/plugins/dotfiles-bay-worktrees.js} \
              ${opencodePluginRuntime}/node_modules
            mkdir -p "$out"
          '';

        opencode-bay-worktrees-actual-contract = let
          workflow = pkgs.rustPlatform.buildRustPackage {
            pname = "bay-contract";
            version = "0.1.0";
            src = builtins.path {
              path = ./modules/jujutsu/jj-workflow;
              name = "jj-workflow-contract-source";
            };
            cargoLock.lockFile = ./modules/jujutsu/jj-workflow/Cargo.lock;
            doCheck = false;
          };
        in
          pkgs.runCommand "opencode-bay-worktrees-actual-contract" {
            nativeBuildInputs = [pkgs.nodejs pkgs.gitMinimal pkgs.jujutsu];
          } ''
            node ${./modules/opencode/tests/bay-worktrees-actual-contract.mjs} \
              ${./modules/opencode/plugins/dotfiles-bay-worktrees.js} \
              ${opencodePluginRuntime}/node_modules \
              ${workflow}/bin/bay ${pkgs.jujutsu}/bin/jj
            mkdir -p "$out"
          '';

        opencode-session-cleanup-contract =
          pkgs.runCommand "opencode-session-cleanup-contract" {
            nativeBuildInputs = [pkgs.python3];
          } ''
            SESSION_CLEANUP_MODULE=${./modules/opencode/session-cleanup.nix} \
              SESSION_CLEANUP_GUARD=${./modules/opencode/service-guard.sh} \
              python3 ${./modules/opencode/test-session-cleanup.py}
            mkdir -p "$out"
          '';

        agent-skill-bundle-audit = let
          auditLib = import ./modules/agent-skills-lib.nix {inherit (nixpkgs) lib;};
          audit = expectedNames:
            auditLib.auditBundle {
              sourceDirectory = inputs.rdny + "/skills";
              layout = "directories";
              inherit expectedNames;
            };
          matched = audit ["rdny-browser"];
          added = audit [];
          removed = audit ["rdny-browser" "retired-skill"];
          renderNames = names:
            if names == []
            then "none"
            else nixpkgs.lib.concatStringsSep ", " names;
        in
          pkgs.runCommand "agent-skill-bundle-audit-test" {} ''
            test '${nixpkgs.lib.boolToString matched.matches}' = true
            test '${renderNames added.added}' = rdny-browser
            test '${renderNames added.removed}' = none
            test '${renderNames removed.added}' = none
            test '${renderNames removed.removed}' = retired-skill
            touch $out
          '';

        agent-skill-deployment-yaml-negative = let
          testConfig = home-manager.lib.homeManagerConfiguration {
            inherit pkgs;
            modules = [
              ./modules/agent-skills.nix
              {
                home.username = "test";
                home.homeDirectory = "/tmp/test-home";
                home.stateVersion = "26.05";
                programs.opencode.enable = true;
                programs.opencode.package = pkgs.hello;
                dotfiles.agentSkills.broken.source = ./tests/agent-skills/malformed/skills/broken/SKILL.md;
              }
            ];
          };
          deployed = testConfig.config.xdg.configFile."opencode/skills/broken";
          manifest = pkgs.writeText "malformed-deployed-skill.json" (builtins.toJSON [
            {
              destination = "opencode/skills/broken";
              source = toString deployed.source;
            }
          ]);
        in
          pkgs.runCommand "agent-skill-deployment-yaml-negative" {
            nativeBuildInputs = [(pkgs.python3.withPackages (python: [python.pyyaml]))];
          } ''
            if python3 ${./modules/opencode/tests/check-deployed-skills.py} ${manifest}; then
              echo "externally sourced malformed deployed skill unexpectedly passed" >&2
              exit 1
            fi
            mkdir -p "$out"
          '';

        rdny-module-completions-and-skills = let
          fakeRdny = pkgs.writeShellApplication {
            name = "rdny";
            text = ''
              case "$1" in
                completion)
                  case "$2" in
                    bash) printf 'complete -F _rdny rdny\n' ;;
                    fish) printf 'complete -c rdny\n' ;;
                    zsh) printf '#compdef rdny\n' ;;
                    *) exit 64 ;;
                  esac
                  ;;
                *) exit 64 ;;
              esac
            '';
          };
          fakeRdnySkill = pkgs.writeText "fake-rdny-browser-SKILL.md" ''
            ---
            name: rdny-browser
            description: test rdny browser skill
            ---
            # rdny browser automation
          '';
          fakeRdnySkillPatch = pkgs.writeText "fake-rdny-browser.patch" ''
            --- a/SKILL.md
            +++ b/SKILL.md
            @@ -6 +6 @@
            -# rdny browser automation
            +# patched rdny browser automation
          '';
          testConfig = home-manager.lib.homeManagerConfiguration {
            inherit pkgs;
            extraSpecialArgs = {
              inherit dotfiles_lib inputs system;
              sshKeys = inputs.base-lib.sshKeys;
              secrets = {};
            };
            modules = [
              ./modules/rdny.nix
              ({lib, ...}: {
                options.dotfiles.opencode.agentTools = lib.mkOption {
                  type = lib.types.listOf lib.types.attrs;
                  default = [];
                };
              })
              {
                home.username = "test";
                home.homeDirectory = "/tmp/test-home";
                home.stateVersion = "26.05";
                programs.opencode.enable = true;
                programs.opencode.package = fakeRdny;
                dotfiles.rdny = {
                  enable = true;
                  package = fakeRdny;
                  environment = {
                    maxDownloadBytes = 1048576;
                    maxRecordingSeconds = 120;
                  };
                };
                dotfiles.agentSkills.rdny-browser = {
                  source = fakeRdnySkill;
                  patches = [fakeRdnySkillPatch];
                  extraText = "## Host workflow\n\nUse the host wrapper.\n";
                };
                dotfiles.agentSkillBundles.rdny.sourceDirectory = inputs.rdny + "/skills";
              }
            ];
          };
          rdnyCompletionPackages = builtins.filter (pkg: nixpkgs.lib.hasPrefix "rdny-completions" (pkg.name or "")) testConfig.config.home.packages;
          rdnyCompletions = builtins.head rdnyCompletionPackages;
          rdnySkill = testConfig.config.xdg.configFile."opencode/skills/rdny-browser".source + "/SKILL.md";
        in
          pkgs.runCommand "rdny-module-completions-and-skills-test" {} ''
            test ${toString (builtins.length rdnyCompletionPackages)} -eq 1
            test -f ${rdnyCompletions}/share/bash-completion/completions/rdny
            test -f ${rdnyCompletions}/share/fish/vendor_completions.d/rdny.fish
            test -f ${rdnyCompletions}/share/zsh/site-functions/_rdny
            ${pkgs.gnugrep}/bin/grep -q '^name: rdny-browser$' ${rdnySkill}
            ${pkgs.gnugrep}/bin/grep -q '^# patched rdny browser automation$' ${rdnySkill}
            ${pkgs.gnugrep}/bin/grep -q '^## Host workflow$' ${rdnySkill}
            ${pkgs.gnugrep}/bin/grep -q '^Use the host wrapper.$' ${rdnySkill}
            if ${pkgs.gnugrep}/bin/grep -q 'install-rdny-opencode-skills' ${testConfig.activationPackage}/activate; then
              echo "rdny skills must be linked from a build-time derivation" >&2
              exit 1
            fi
            test '${testConfig.config.home.sessionVariables.RDNY_MAX_DOWNLOAD_BYTES}' = 1048576
            test '${testConfig.config.home.sessionVariables.RDNY_MAX_RECORDING_SECONDS}' = 120
            touch $out
          '';
      };
    });
}
