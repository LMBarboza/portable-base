#!/usr/bin/env bash
set -euo pipefail

# Pinned nix-portable release for reproducible bootstraps.
NP_VERSION="v012"
NP_SHA256_x86_64="b409c55904c909ac3aeda3fb1253319f86a89ddd1ba31a5dec33d4a06414c72a"
NP_SHA256_aarch64="af41d8defdb9fa17ee361220ee05a0c758d3e6231384a3f969a314f9133744ea"

usage() {
  cat >&2 <<EOF
Usage: $(basename "$0") [options] [-- command [args...]]

  -u, --update          force re-applying the Home Manager config
      --upgrade[=INPUT] update flake inputs (all, or just INPUT, e.g. =base),
                        then re-apply
      --apply-only      apply the config if needed, then exit (no shell)
      --gc              garbage-collect the Nix store before starting
      --uninstall       delete the whole environment (this directory)
  -h, --help            show this help

With no options: download nix-portable the first time, re-apply the config
only if nix/ changed, and start fish. With "-- command", run that command
inside the environment instead of an interactive shell.
EOF
}

# Source lives in $REPO/{scripts,nix}; the portable $HOME is $REPO/home.
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FLAKE_DIR="$REPO/nix"
PORTABLE_HOME="$REPO/home"
NP_BIN="$PORTABLE_HOME/nix-portable"

if [ "${HOME:-}" = "$PORTABLE_HOME" ]; then
  echo "Already inside this environment. Use 'update' to re-apply the config," >&2
  echo "or exit the shell and run ./activate.sh from the host." >&2
  exit 1
fi

mkdir -p "$PORTABLE_HOME"
cd "$PORTABLE_HOME"

export PORTABLE_HOME
export PORTABLE_REPO="$REPO"
export USER="${USER:-$(whoami)}"
REAL_HOME="$HOME"
export HOME="$PORTABLE_HOME"
export NP_LOCATION="$PORTABLE_HOME/.nix-data"

# The host locale archive may be absent.
export LANG=C.UTF-8 LC_ALL=C.UTF-8

# Host dynamic-linker overrides would make the bundled binaries load host
# libraries (classic failure: host glibc + bundled ld.so -> "undefined symbol:
# __tunable_is_initialized"). Drop them so the env is self-contained.
unset LD_LIBRARY_PATH LD_PRELOAD LD_AUDIT

force_activate=0
do_gc=0
do_uninstall=0
apply_only=0
upgrade=""
cmd=()
while [ $# -gt 0 ]; do
  case "$1" in
  -u | --update) force_activate=1 ;;
  --upgrade) upgrade="all" ;;
  --upgrade=*) upgrade="${1#--upgrade=}" ;;
  --apply-only) apply_only=1 ;;
  --gc) do_gc=1 ;;
  --uninstall) do_uninstall=1 ;;
  -h | --help)
    usage
    exit 0
    ;;
  --)
    shift
    cmd=("$@")
    break
    ;;
  *)
    echo "Unknown option: $1" >&2
    usage
    exit 1
    ;;
  esac
  shift
done

# --- Uninstall --------------------------------------------------------------
# The Nix store is read-only (no write bit on dirs), so a plain rm -rf fails.
if [ "$do_uninstall" -eq 1 ]; then
  echo "This PERMANENTLY deletes the whole environment:" >&2
  echo "  $REPO" >&2
  printf "Are you sure? (y/N): " >&2
  read -r reply
  case "$reply" in
  y | Y) ;;
  *)
    echo "Cancelled." >&2
    exit 1
    ;;
  esac
  chmod -R u+w "$REPO"
  rm -rf "$REPO"
  echo "Environment removed." >&2
  exit 0
fi

mkdir -p "$NP_LOCATION"

# --- Reuse existing host caches inside the portable HOME ----------------------
# Only when they already exist on the host; a clean host gets nothing created.
LINKED_PATHS=(
  ".cache/huggingface"
  ".cache/uv"
  ".docker"
)
for rel in "${LINKED_PATHS[@]}"; do
  real="$REAL_HOME/$rel"
  link="$PORTABLE_HOME/$rel"
  [ -e "$real" ] || continue
  mkdir -p "$(dirname "$link")"
  ln -sfn "$real" "$link"
done

# --- Pick a runtime ---------------------------------------------------------
# Prefer bwrap (needs unprivileged user namespaces); otherwise nix-portable
# falls back to proot, which works but is much slower.
if command -v unshare >/dev/null 2>&1 && unshare --user --map-root-user true 2>/dev/null; then
  export NP_RUNTIME="${NP_RUNTIME:-bwrap}"
else
  echo "Warning: unprivileged user namespaces are not available on this machine;" >&2
  echo "         nix-portable will use proot (slow). See README > Performance." >&2
fi

# --- Download nix-portable on first use (pinned, checksum-verified) ---------
if [ ! -f "$NP_BIN" ]; then
  arch="$(uname -m)"
  sha_var="NP_SHA256_${arch}"
  expected_sha="${!sha_var:-}"
  if [ -z "$expected_sha" ]; then
    echo "Unsupported architecture: $arch" >&2
    exit 1
  fi

  echo "--- Downloading nix-portable $NP_VERSION ($arch) ---"
  curl -fL "https://github.com/DavHau/nix-portable/releases/download/$NP_VERSION/nix-portable-$arch" -o "$NP_BIN.tmp"
  echo "$expected_sha  $NP_BIN.tmp" | sha256sum -c -
  chmod +x "$NP_BIN.tmp"
  mv "$NP_BIN.tmp" "$NP_BIN"
fi

# --- Nix settings -------------------------------------------------------------
# Numtide's cache has llm-agents' packages (claude-code) prebuilt. Building
# them locally fails under proot (see below), and it's slow anyway.
export NIX_CONFIG="${NIX_CONFIG:+$NIX_CONFIG
}extra-substituters = https://cache.numtide.com
extra-trusted-public-keys = niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="

# Under proot, builders see nix-portable's "emptyroot" as / and can create
# /homeless-shelter in it (e.g. fish creating ~/.config while a build checks
# a script). After that, every build fails with "home directory
# '/homeless-shelter' exists". Remove any leftover and make emptyroot read-only.
emptyroot="$NP_LOCATION/.nix-portable/emptyroot"
[ -d "$emptyroot" ] || "$NP_BIN" nix --version >/dev/null
if [ -d "$emptyroot" ]; then
  chmod u+w "$emptyroot"
  rm -rf "$emptyroot/homeless-shelter"
  chmod 555 "$emptyroot"
fi

# --- Optionally update flake inputs ------------------------------------------
if [ -n "$upgrade" ]; then
  if [ "$upgrade" = "all" ]; then
    "$NP_BIN" nix flake update --flake "path:$FLAKE_DIR"
  else
    "$NP_BIN" nix flake update "$upgrade" --flake "path:$FLAKE_DIR"
  fi
fi

# --- Apply Home Manager only when the config changed --------------------------
config_hash() {
  find "$FLAKE_DIR" -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum | cut -d' ' -f1
}

marker="$NP_LOCATION/.last-activation"
current_hash="$(config_hash)"

need_activate=0
if [ "$force_activate" -eq 1 ]; then
  need_activate=1
elif [ ! -L "$PORTABLE_HOME/.nix-profile" ]; then
  need_activate=1
elif [ ! -f "$marker" ] || [ "$(cat "$marker")" != "$current_hash" ]; then
  need_activate=1
fi

if [ "$need_activate" -eq 1 ]; then
  "$NP_BIN" nix run --impure "path:$FLAKE_DIR#homeConfigurations.config.activationPackage"
  printf '%s\n' "$current_hash" >"$marker"
fi

if [ "$do_gc" -eq 1 ]; then
  "$NP_BIN" nix-collect-garbage -d
fi

[ "$apply_only" -eq 1 ] && exit 0

# --- Enter the environment ----------------------------------------------------
# Everything has to run under nix-portable (that's what mounts /nix/store).
fish_shell=("$NP_BIN" nix shell --impure "path:$FLAKE_DIR#homeConfigurations.config.pkgs.fish" -c fish)
if [ ${#cmd[@]} -gt 0 ]; then
  exec "${fish_shell[@]}" -c 'exec $argv' "${cmd[@]}"
fi
exec "${fish_shell[@]}"
