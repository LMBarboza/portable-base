#!/usr/bin/env bash
set -euo pipefail

# Empacota o ambiente em um único tarball para transportar sem git.
#
#   ./scripts/export.sh         só a fonte (nix/ + scripts); alvo precisa de rede
#   ./scripts/export.sh --full  bundle completo (offline): nix-portable + store
#
# Restaurar no destino (mesma arquitetura):
#   tar xzf portable-env-*.tar.gz && cd portable-env && ./activate.sh

usage() {
  cat >&2 <<EOF
Uso: $(basename "$0") [opções]

      --full         bundle completo e offline (inclui o store realizado); mesma
                     arquitetura de CPU no destino e arquivo grande
      --no-gc        não roda nix-collect-garbage antes de empacotar (modo --full)
  -o, --output ARQ   caminho do tarball (padrão: ../<dir>-<data>[-full].tar.gz)
  -h, --help         mostra esta ajuda

Sem opções: empacota só a fonte (nix/ + scripts); o destino rebaixa o
nix-portable e os pacotes (precisa de rede). Arquivo pequeno.
EOF
}

# scripts/ está na raiz do repo. REPO é o que empacotamos (o clone inteiro);
# PORTABLE_HOME é o $HOME portátil (REPO/home, com o store) e NP_BIN o binário
# do nix-portable usado no gc pré-empacotamento.
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PORTABLE_HOME="$REPO/home"
NP_BIN="$PORTABLE_HOME/nix-portable"
cd "$REPO"

full=0
no_gc=0
out=""
while [ $# -gt 0 ]; do
  case "$1" in
  --full) full=1 ;;
  --no-gc) no_gc=1 ;;
  -o | --output)
    out="${2:-}"
    [ -n "$out" ] || {
      echo "--output requer um caminho" >&2
      exit 1
    }
    shift
    ;;
  -h | --help)
    usage
    exit 0
    ;;
  *)
    echo "Opção desconhecida: $1" >&2
    usage
    exit 1
    ;;
  esac
  shift
done

base="$(basename "$REPO")"
parent="$(dirname "$REPO")"
stamp="$(date +%Y%m%d)"
suffix=""
[ "$full" -eq 1 ] && suffix="-full"
# Só gera o nome padrão se -o/--output não foi passado.
[ -n "$out" ] || out="${base}-${stamp}${suffix}.tar.gz"

if [ "$full" -eq 0 ]; then
  echo "--- Empacotando (fonte): activate.sh + nix/ + scripts/ + README ---"
  # scripts/ inteiro: assim um script novo entra no bundle sem editar isto.
  tar czf "$out" -C "$parent" \
    "$base/activate.sh" \
    "$base/nix" \
    "$base/scripts" \
    "$base/README.md"
else
  # Reduz o store ao que o profile realmente referencia antes de empacotar.
  if [ "$no_gc" -eq 0 ] && [ -x "$NP_BIN" ]; then
    echo "--- Coletando lixo do Nix store (use --no-gc para pular) ---"
    HOME="$PORTABLE_HOME" \
      USER="${USER:-$(whoami)}" \
      NP_LOCATION="$PORTABLE_HOME/.nix-data" \
      "$NP_BIN" nix-collect-garbage -d
  fi

  echo "--- Empacotando (full/offline): isso pode demorar ---"
  # Exclui ruído e arquivos específicos do host de origem:
  #  - históricos, caches e .git não são necessários;
  #  - fingerprint/last_runtime fazem o nix-portable redetectar o runtime
  #    (bwrap vs proot) na máquina de destino.
  tar czf "$out" -C "$parent" \
    --exclude="$base/.git" \
    --exclude="$base/home/.cache" \
    --exclude="$base/home/.config/nix/github-token.conf" \
    --exclude="$base/home/.config/gh/token" \
    --exclude="$base/home/.config/gh/hosts.yml" \
    --exclude="$base/home/.bash_history" \
    --exclude="$base/home/.local/share/fish/fish_history" \
    --exclude="$base/home/.nix-data/.nix-portable/conf/fingerprint" \
    --exclude="$base/home/.nix-data/.nix-portable/conf/last_runtime" \
    --exclude="$base/home/.nix-data/.nix-portable/conf/last_auto_runtime" \
    "$base"
fi

size="$(du -h "$out" | cut -f1)"
echo
echo "✓ Gerado: $out ($size)"
echo
echo "No destino (mesma arquitetura de CPU):"
echo "  tar xzf $(basename "$out") && cd $base && ./activate.sh"
if [ "$full" -eq 1 ]; then
  echo
  echo "Bundle offline: o store vai junto, então não precisa de rede."
  echo "Se restaurado em outro caminho, o primeiro ./activate.sh re-ativa o"
  echo "Home Manager (offline, usando o store empacotado) para refazer os links."
fi
