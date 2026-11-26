{ lib, pkgs, ... }:
{
  # Commits and PRs made in this env are the developer's responsibility alone:
  # Claude Code must not add "Co-Authored-By: Claude" trailers or "Generated
  # with Claude Code" lines. ~/.claude/settings.json is also written by Claude
  # itself (/config, /model, ...), so merge the keys in instead of linking a
  # read-only file over it.
  home.activation.claudeNoAttribution = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    f="$HOME/.claude/settings.json"
    run mkdir -p "$HOME/.claude"
    [ -s "$f" ] || echo '{}' > "$f"
    tmp="$(mktemp)"
    if ${pkgs.jq}/bin/jq '.attribution = {commit: "", pr: ""} | del(.includeCoAuthoredBy)' "$f" > "$tmp"; then
      run mv "$tmp" "$f"
    else
      rm -f "$tmp"
      echo "claudeNoAttribution: $f is not valid JSON, left unchanged" >&2
    fi
  '';
}
