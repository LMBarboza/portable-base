{ pkgs, username, homeDir, ... }:
{
  home.username = username;
  home.homeDirectory = homeDir;
  home.stateVersion = "26.05";
  home.extraActivationPath = [ pkgs.nix ];

  # General tools. Project-specific tooling goes in the project's project.nix.
  home.packages = with pkgs; [
    nix
    git
    curl
    wget
    unzip
    jq
    ripgrep
    fd
    bat
    tree
    ncdu
    yazi
    btop
    fastfetch
    uv
    fnm
    llm-agents.claude-code
  ];

  programs.zoxide.enable = true; # `z <dir>`; plain `cd` is untouched
  programs.fzf.enable = true; # Ctrl-R history, Ctrl-T files, Alt-C dirs

  programs.home-manager.enable = true;
}
