{ lib, pkgs, ... }:
{
  programs.fish = {
    enable = true;

    plugins = [
      # run bash scripts and keep their env changes: `bass source foo.sh`
      { name = "bass"; src = pkgs.fishPlugins.bass.src; }
    ];

    # Runs for every fish, interactive or not (e.g. `./activate.sh -- cmd`).
    shellInit = ''
      # activate.sh enters through `nix shell`, which does not add the profile.
      fish_add_path --global --move --path $HOME/.nix-profile/bin
      set -gx SHELL $HOME/.nix-profile/bin/fish

      # The host's locale archive may be missing; C.UTF-8 always exists.
      for v in (set --names | string match 'LC_*')
          set -e $v
      end
      set -e LANGUAGE
      set -gx LANG C.UTF-8
      set -gx LC_ALL C.UTF-8
    '';

    interactiveShellInit = lib.mkMerge [
      # Must come before the fzf/zoxide hooks: switching key-binding mode
      # afterwards would wipe the bindings they add.
      (lib.mkBefore ''
        set -g fish_key_bindings fish_vi_key_bindings
      '')
      ''
        set -g fish_greeting

        # Same colors as the host fish
        set -g fish_color_autosuggestion brblack
        set -g fish_color_cancel -r
        set -g fish_color_command blue
        set -g fish_color_comment red
        set -g fish_color_cwd green
        set -g fish_color_cwd_root red
        set -g fish_color_end green
        set -g fish_color_error brred
        set -g fish_color_escape brcyan
        set -g fish_color_history_current --bold
        set -g fish_color_host normal
        set -g fish_color_host_remote yellow
        set -g fish_color_normal normal
        set -g fish_color_operator brcyan
        set -g fish_color_param cyan
        set -g fish_color_quote yellow
        set -g fish_color_redirection cyan --bold
        set -g fish_color_search_match bryellow --background=brblack
        set -g fish_color_selection white --bold --background=brblack
        set -g fish_color_status red
        set -g fish_color_user brgreen
        set -g fish_color_valid_path --underline
        set -g fish_pager_color_completion normal
        set -g fish_pager_color_description yellow -i
        set -g fish_pager_color_prefix normal --bold --underline
        set -g fish_pager_color_progress brwhite --background=cyan
        set -g fish_pager_color_selected_background -r

        # Stable path for a forwarded SSH agent (ssh -A), so long-lived tmux
        # sessions keep working after you reconnect.
        if set -q SSH_AUTH_SOCK; and test "$SSH_AUTH_SOCK" != "$HOME/.ssh/agent.sock"; and test -S "$SSH_AUTH_SOCK"
            mkdir -p $HOME/.ssh
            ln -sf $SSH_AUTH_SOCK $HOME/.ssh/agent.sock
        end
        test -L $HOME/.ssh/agent.sock; and set -gx SSH_AUTH_SOCK $HOME/.ssh/agent.sock

        # Node versions (replaces nvm)
        fnm env --use-on-cd --shell fish | source
      ''
    ];

    functions = {
      sandbox = {
        description = "Run a command confined to the current directory";
        body = ''"$PORTABLE_REPO/scripts/sandbox.sh" $argv'';
      };
      update = {
        description = "Re-apply the Home Manager config of this env";
        body = ''nix run --impure "path:$PORTABLE_REPO/nix#homeConfigurations.config.activationPackage" $argv'';
      };
    };
  };
}
