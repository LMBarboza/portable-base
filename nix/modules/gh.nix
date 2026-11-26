{ pkgs, ... }:
let
  # gh has its own token, separate from the scope-less one Nix uses (home.nix):
  # if neither GH_TOKEN nor GITHUB_TOKEN is set, read it from
  # ~/.config/gh/token (one line, lives in the gitignored portable home).
  # Without the file gh falls back to its own `gh auth login` state.
  gh = pkgs.symlinkJoin {
    name = "gh-${pkgs.gh.version}";
    paths = [ pkgs.gh ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/gh --run '
        if [ -z "''${GH_TOKEN:-}" ] && [ -z "''${GITHUB_TOKEN:-}" ]; then
          _f="''${XDG_CONFIG_HOME:-$HOME/.config}/gh/token"
          if [ -r "$_f" ]; then
            _t="$(${pkgs.coreutils}/bin/tr -d "[:space:]" < "$_f")"
            [ -n "$_t" ] && export GH_TOKEN="$_t"
          fi
          unset _f _t
        fi'
    '';
    inherit (pkgs.gh) meta;
  };
in
{
  programs.gh = {
    enable = true;
    package = gh;
    settings.git_protocol = "https";
    # `git push https://github.com/...` authenticates through gh (same token).
    gitCredentialHelper.enable = true;
  };
}
