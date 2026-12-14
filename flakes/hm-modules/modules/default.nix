{dotfiles_lib, ...}: {
  imports = [
    ./agent-workflows.nix
    ./codex
    ./darwin-apps.nix
    ./gui
    ./signing.nix
    ./granola.nix
    ./linear-cli
    ./rdny.nix
    ./meganz.nix
    ./dev-cache.nix
    ./shell.nix
    ./opencode
    ./opencode/session-cleanup.nix
    ./helix
    ./helix-terminal-tools
    ./cosmic-workstation.nix
    ./hyprland-workstation.nix
  ];
  options.dotfiles = with dotfiles_lib.options; {
    enable = mkDefaultEnabledOption "enables the dotfiles home manager module.";
  };
}
