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

  # GitHub limits unauthenticated API calls (which `nix flake update` makes) to
  # 60/hour per IP. Put `access-tokens = github.com=<token>` in
  # ~/.config/nix/github-token.conf (lives in the gitignored portable home).
  # `!include` silently skips the file if it doesn't exist.
  xdg.configFile."nix/nix.conf".text = ''
    !include github-token.conf
  '';

  programs.zoxide.enable = true; # `z <dir>`; plain `cd` is untouched
  programs.fzf.enable = true; # Ctrl-R history, Ctrl-T files, Alt-C dirs

  programs.home-manager.enable = true;
}
