{
  lib,
  pkgs,
  ...
}: let
  names = [
    "advisor-council"
    "conventional-commits"
    "test-curation"
    "teach"
    "project-map"
    "recall"
    "review-queue"
    "epd-on-call"
    "impactful-writing"
    "technical-writing"
    "rust-cargo"
  ];
in {
  imports = [./agent-skills.nix];
  dotfiles.agentSkills =
    lib.genAttrs names (name: {
      source = lib.mkDefault ./opencode/skills/${name};
      targets = lib.mkDefault ["opencode" "codex" "claude-code"];
    })
    // lib.mapAttrs (_: source: {
      source = lib.mkDefault source;
      targets = lib.mkDefault ["codex" "claude-code"];
    }) (import ./agent-research-skills.nix {inherit pkgs;});
}
