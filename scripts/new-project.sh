#!/usr/bin/env bash
set -euo pipefail

# new-project.sh — create a new portable env for a project, built on this base.
#
#   scripts/new-project.sh <dir> [--base FLAKE_URL]
#
# Copies activate.sh, scripts/ and template/ into <dir>, points its flake at
# this base and runs `git init`. Default base URL: this repo's GitHub remote
# (github:owner/repo?dir=nix) if it has one, else the local clone
# (git+file://...?dir=nix — only committed changes are seen).

BASE_REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

usage() { sed -n '/^# new-project/,/^$/p' "$0" | sed 's/^# \{0,1\}//'; }

dest=""
base_url=""
while [ $# -gt 0 ]; do
  case "$1" in
  --base)
    base_url="${2:?--base needs a flake URL}"
    shift
    ;;
  -h | --help)
    usage
    exit 0
    ;;
  -*)
    echo "Unknown option: $1" >&2
    exit 1
    ;;
  *) dest="$1" ;;
  esac
  shift
done
[ -n "$dest" ] || {
  usage
  exit 1
}

if [ -z "$base_url" ]; then
  origin="$(git -C "$BASE_REPO" remote get-url origin 2>/dev/null || true)"
  if [[ "$origin" =~ github\.com[:/]([^/]+)/([^/]+)$ ]]; then
    base_url="github:${BASH_REMATCH[1]}/${BASH_REMATCH[2]%.git}?dir=nix"
  else
    base_url="git+file://$BASE_REPO?dir=nix"
  fi
fi

if [ -e "$dest" ] && [ -n "$(ls -A "$dest" 2>/dev/null)" ]; then
  echo "Error: $dest already exists and is not empty." >&2
  exit 1
fi

mkdir -p "$dest/scripts"
dest="$(cd "$dest" && pwd)"
name="$(basename "$dest")"

cp "$BASE_REPO/activate.sh" "$dest/"
cp "$BASE_REPO/scripts/sandbox.sh" "$BASE_REPO/scripts/export.sh" "$dest/scripts/"
cp -r "$BASE_REPO/template/." "$dest/"
sed -i "s|@BASE_URL@|$base_url|; s|@NAME@|$name|" "$dest/nix/flake.nix"
git -C "$dest" init -q

echo "Created $dest (base: $base_url)"
echo "Next:"
echo "  cd $dest"
echo "  \$EDITOR nix/project.nix   # project packages and settings"
echo "  ./activate.sh"
