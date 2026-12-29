{
  config,
  lib,
  pkgs,
  ...
}: let
  grammar = pkgs.tree-sitter.buildGrammar {
    language = "blood";
    version = "0.1.0";
    src = pkgs.blood.grammarSource;
    location = "editors/tree-sitter";
    generate = true;
  };
in {
  imports = [./agent-skills.nix];

  home.packages = [pkgs.blood];

  dotfiles.agentSkills.blood = {
    source = "${pkgs.blood}/libexec/blood/share/skill";
    targets = ["opencode" "codex" "claude-code"];
    extraText = ''
      ## Local installation

      Home Manager supplies Blood and this skill together. Skip the installer and
      `blood update`. Run `update-flakes` in dotfiles to upgrade.
    '';
  };

  xdg.configFile = lib.mkIf config.programs.helix.enable {
    "helix/runtime/grammars/blood.so".source = "${grammar}/parser";
    "helix/runtime/queries/blood".source = "${grammar}/queries";
  };

  programs.helix.languages = lib.mkIf config.programs.helix.enable {
    language-server.blood = {
      command = "blood";
      args = ["lsp"];
    };
    language = [
      {
        name = "blood";
        scope = "source.blood";
        file-types = ["blood"];
        roots = ["workspace.blood" "package.blood"];
        comment-token = "//";
        language-servers = ["blood"];
        indent = {
          tab-width = 4;
          unit = "    ";
        };
      }
    ];
  };
}
