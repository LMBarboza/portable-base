#!/usr/bin/env bash
set -euo pipefail

# sandbox.sh — roda um comando confinado, com o toolchain do portable-env.
#
# O diretório de trabalho atual (cwd) vira o ÚNICO lugar gravável e o HOME do
# processo. O store do Nix entra read-only (as ferramentas existem, mas o
# processo não as corrompe); o resto do sistema fica read-only ou invisível.
# Ideal para soltar um agente de IA num repo sem que ele alcance ~/.ssh, suas
# outras pastas, ou o resto do servidor.
#
# Rode de DENTRO do shell do activate.sh (onde há a função `sandbox`):
#   cd ~/code/my-app
#   sandbox [--ro PATH]... [--rw PATH]... [--no-net] -- <cmd> [args...]
#
#   --ro PATH    expõe PATH read-only, no mesmo caminho (repetível)
#   --rw PATH    expõe PATH gravável, no mesmo caminho (repetível)
#   --no-net     corta a rede (por padrão a rede fica ligada)
#   -h, --help   esta ajuda
#
# Sem comando após `--`, abre um `fish`.
#
# Como funciona: dentro do activate.sh o store já está montado em /nix; este script
# usa o `bwrap` empacotado para reconfinar o comando num root mínimo.

# Imprime o bloco de comentários do cabeçalho (entre a shebang e a 1ª linha
# em branco) como texto de ajuda, tirando o "# " da frente.
usage() { sed -n '/^# sandbox/,/^$/p' "$0" | sed 's/^# \{0,1\}//'; }

# scripts/ está na raiz do repo; o $HOME portátil é $REPO/home.
PORTABLE_HOME="$(cd "$(dirname "${BASH_SOURCE[0]}")/../home" && pwd)"

# O cwd é o workspace — capturado antes de qualquer coisa.
WORKSPACE="$(pwd)"

RO_LIST=""
RW_LIST=""
NET=1
while [ $# -gt 0 ]; do
  case "$1" in
  --ro)
    RO_LIST+="$(realpath -- "$2")"$'\n'
    shift 2
    ;;
  --rw)
    RW_LIST+="$(realpath -- "$2")"$'\n'
    shift 2
    ;;
  --no-net)
    NET=0
    shift
    ;;
  -h | --help)
    usage
    exit 0
    ;;
  --)
    shift
    break
    ;;
  *)
    echo "Opção desconhecida: $1" >&2
    usage
    exit 1
    ;;
  esac
done

# Comando a rodar lá dentro (default: fish).
[ $# -eq 0 ] && set -- fish

# Precisa rodar de dentro do env (toolchain montado em /nix). O profile só
# resolve para um diretório existente quando o store está montado; de um shell
# normal do host ele aponta para um path inexistente.
PROFILE_DIR="$(readlink -f "$PORTABLE_HOME/.nix-profile" 2>/dev/null || true)"
if [ -z "$PROFILE_DIR" ] || [ ! -d "$PROFILE_DIR/bin" ]; then
  echo "Erro: rode o sandbox de dentro do shell do activate.sh (função 'sandbox')." >&2
  echo "      O toolchain precisa estar montado." >&2
  exit 1
fi

# O confinamento É o bwrap, e o bwrap empacotado não é setuid: sem user
# namespaces ele não cria o sandbox. Não há fallback seguro — recusamos (falha
# fechada) em vez de rodar o comando sem isolamento.
if ! command -v unshare >/dev/null 2>&1 || ! unshare --user --map-root-user true 2>/dev/null; then
  echo "Erro: esta máquina não permite unprivileged user namespaces" >&2
  exit 1
fi

BW="$PORTABLE_HOME/.nix-data/.nix-portable/bin/bwrap"
[ -x "$BW" ] || {
  echo "bwrap empacotado não encontrado em $BW" >&2
  exit 1
}

args=(
  --unshare-all
  --die-with-parent
  --ro-bind /nix /nix
  --ro-bind /usr /usr
  --ro-bind /bin /bin
  --ro-bind /lib /lib
  --proc /proc
  --dev /dev
  --tmpfs /tmp
  --setenv HOME "$WORKSPACE"
  --setenv PATH "$PROFILE_DIR/bin:/usr/bin:/bin"
  --setenv TERM "${TERM:-xterm}"
  --setenv USER "${USER:-agent}"
  --chdir "$WORKSPACE"
  --bind "$WORKSPACE" "$WORKSPACE"
)
[ -d /lib64 ] && args+=(--ro-bind /lib64 /lib64)

# Arquivos mínimos de /etc: DNS, hosts, usuários e CA certs. Bind seletivo
# (não o /etc inteiro) para não vazar segredos do host.
for f in /etc/resolv.conf /etc/hosts /etc/nsswitch.conf \
  /etc/passwd /etc/group /etc/ssl /etc/static/ssl; do
  [ -e "$f" ] && args+=(--ro-bind "$f" "$f")
done

[ "$NET" = 1 ] && args+=(--share-net)

# Montagens extras pedidas pelo usuário (mesmo caminho dentro e fora).
while IFS= read -r p; do [ -n "$p" ] && args+=(--ro-bind "$p" "$p"); done <<<"$RO_LIST"
while IFS= read -r p; do [ -n "$p" ] && args+=(--bind "$p" "$p"); done <<<"$RW_LIST"

exec "$BW" "${args[@]}" -- "$@"
