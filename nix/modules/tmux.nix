{ config, pkgs, ... }:
let
  # The theme you use on the host (TPM: dreamsofcode-io/catppuccin-tmux). It's
  # a fork, not the catppuccin plugin in nixpkgs, so the source is fetched
  # pinned to the commit you have installed and run directly. (Wrapping it with
  # tmuxPlugins.mkTmuxPlugin needs a local build, which fails under proot.)
  catppuccin-dreamsofcode = pkgs.fetchFromGitHub {
    owner = "dreamsofcode-io";
    repo = "catppuccin-tmux";
    rev = "b4e0715356f820fc72ea8e8baf34f0f60e891718";
    hash = "sha256-FJHM6LJkiAwxaLd5pnAoF3a7AE1ZqHWoCpUJE0ncCA8=";
  };
in
{
  # Your host tmux.conf, with plugins from Nix instead of TPM.
  programs.tmux = {
    enable = true;
    prefix = "C-o";
    baseIndex = 1;
    keyMode = "vi";
    mouse = true;
    escapeTime = 0; # Home Manager defaults to 500ms, too slow for nvim
    historyLimit = 50000;
    sensibleOnTop = true; # tmux-sensible

    plugins = with pkgs.tmuxPlugins; [
      vim-tmux-navigator
      yank
    ];

    extraConfig = ''
      set -g default-terminal "$TERM"
      set -ag terminal-overrides ",$TERM:Tc"

      set -g pane-base-index 1
      set-window-option -g pane-base-index 1
      set-option -g renumber-windows on

      bind-key -T copy-mode-vi v send-keys -X begin-selection
      bind-key -T copy-mode-vi C-v send-keys -X rectangle-toggle
      bind-key -T copy-mode-vi y send-keys -X copy-selection-and-cancel

      bind '"' split-window -v -c "#{pane_current_path}"
      bind % split-window -h -c "#{pane_current_path}"

      # Copy over SSH too (OSC 52), for remote machines without xclip/wl-copy.
      set -g set-clipboard on

      # The env's fish, not the host shell.
      set -g default-shell "${config.programs.fish.package}/bin/fish"

      # Theme last, like TPM's `run` at the end of your tmux.conf.
      run-shell "${pkgs.bash}/bin/bash ${catppuccin-dreamsofcode}/catppuccin.tmux"
    '';
  };
}
