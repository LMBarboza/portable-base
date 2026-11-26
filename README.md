# portable-base

My shell and editor setup, packaged so every project can get its own portable
dev environment on machines **without root/sudo**. Built on
[nix-portable](https://github.com/DavHau/nix-portable) and
[Home Manager](https://github.com/nix-community/home-manager) (adapted from a
friend's portable-env).

What the base gives every env:

| | |
|---|---|
| Shell | fish (vi bindings, my colors), starship prompt, zoxide (`z`), fzf, bass |
| Editor | Neovim with my NvChad config; LSPs/formatters/linters come from Nix (clangd, clang-format, lua-ls, pyright, asm-lsp, stylua, black, luacheck) |
| tmux | prefix `C-o`, catppuccin (dreamsofcode fork), vim-tmux-navigator, tmux-yank, sensible |
| Tools | git, ripgrep, fd, bat, btop, yazi, ncdu, tree, jq, uv, fnm, claude-code |

## Layout

```
activate.sh            bootstrap + enter the env (same file in every project)
scripts/
  sandbox.sh           run a command confined to the cwd (bwrap)
  export.sh            pack the env into a tarball (source or full/offline)
  new-project.sh       create a new project env from template/
nix/
  flake.nix            exports homeManagerModules.default and lib.mkEnv
  modules/             fish, starship, tmux, git, neovim, packages
  config/              nvim (NvChad) and starship.toml, used verbatim
template/              skeleton of a project env (nix/flake.nix + nix/project.nix)
```

`home/` is created at runtime and is the env's `$HOME` (Nix store, caches,
dotfiles). It's git-ignored. Deleting the directory removes everything.

## Creating a project env

```bash
scripts/new-project.sh ~/cesar/tt-metal-env
cd ~/cesar/tt-metal-env
$EDITOR nix/project.nix     # project packages, env vars, fish functions
./activate.sh
```

A project env is small: its `nix/flake.nix` takes this repo as the `base`
input and calls `base.lib.mkEnv { modules = [ ./project.nix ]; }`.
`project.nix` is an ordinary Home Manager module, so it can add packages, set
`home.sessionVariables`, add fish functions, or change nvim's clangd with
`portable.neovim.clangTools`.

The base URL defaults to this repo's GitHub remote (`github:owner/repo?dir=nix`)
or, without one, the local clone (`git+file://…?dir=nix`, which **only sees
committed changes**).

### Updating projects after changing the base

Commit (and push) the change here, then in each project:

```bash
./activate.sh --upgrade=base
```

`activate.sh` and `scripts/` are copied into each project, so changes to them
must be copied over by hand.

## activate.sh

```bash
./activate.sh                 # enter fish (applies the config only if nix/ changed)
./activate.sh -- nvim foo.c   # run one command inside the env
./activate.sh -u              # force re-applying the config
./activate.sh --upgrade[=X]   # update flake inputs (all, or just X), then apply
./activate.sh --apply-only    # apply if needed, don't start a shell
./activate.sh --gc            # garbage-collect the Nix store
./activate.sh --uninstall     # delete the env (fixes read-only store perms)
```

Inside the env: `update` re-applies the config, and `sandbox -- cmd` runs a
command confined to the current directory (needs user namespaces).

## Updating claude-code (and other inputs)

claude-code comes from [numtide/llm-agents.nix](https://github.com/numtide/llm-agents.nix)
and is pinned by `nix/flake.lock`. Its built-in auto-updater is disabled (the
binary lives in the read-only Nix store), so update it through the flake:

```bash
./activate.sh --upgrade=llm-agents     # from the host
# or, inside the env:
nix flake update llm-agents --flake "path:$PORTABLE_REPO/nix" && update
```

Then commit `nix/flake.lock`. Note that `activate.sh` refuses to run from
inside the env.

### GitHub token (API rate limit)

`nix flake update` queries the GitHub API, which allows only 60
unauthenticated requests per hour **per IP**. On shared networks that runs out
quickly (`HTTP error 403 … API rate limit exceeded`). The base makes Nix
include `~/.config/nix/github-token.conf` if it exists, so put a token there
once per machine (a classic token with **no scopes** is enough):

```bash
# in a real terminal, inside the env (outside it: ~/…/home/.config/nix/…)
nvim ~/.config/nix/github-token.conf
# contents (one line):
access-tokens = github.com=ghp_yourtoken
chmod 600 ~/.config/nix/github-token.conf
```

The file lives in the git-ignored `home/` and is excluded from
`scripts/export.sh` tarballs.

### GitHub CLI token

`gh` uses a **separate** token, so the scope-less Nix token stays harmless if
it leaks. Its wrapper exports `~/.config/gh/token` as `GH_TOKEN` unless
`GH_TOKEN`/`GITHUB_TOKEN` is already set (without the file, `gh auth login`
works as usual). gh is also git's credential helper for `https://github.com`,
so HTTPS pushes use this token. Give it the `repo`, `read:org` and (to edit
Actions files) `workflow` scopes:

```bash
nvim ~/.config/gh/token          # one line: ghp_yourtoken
chmod 600 ~/.config/gh/token
gh auth status
```

`token` and `hosts.yml` are excluded from `scripts/export.sh` tarballs.

## Claude Code: no commit attribution

Commits and PRs made in the env are the developer's sole responsibility. On
every `update`, Home Manager merges `"attribution": {"commit": "", "pr": ""}`
into `~/.claude/settings.json`, so Claude Code adds no `Co-Authored-By` or
"Generated with Claude Code" lines. The rest of the file is left alone.

## Neovim

The NvChad config in `nix/config/nvim` is linked read-only into the env.
lazy.nvim downloads plugins on first start, at the commits in
`nix/config/nvim/lazy-lock.json`. The working lockfile lives in
`home/.local/share/nvim/lazy-lock.json`. After a `:Lazy update` you like, copy
it back to `nix/config/nvim/lazy-lock.json` and commit.

Mason is still installed, but nothing installs through it automatically. LSP
servers and formatters come from Nix and sit only on nvim's PATH, not the
shell's.

Changing the theme from inside nvim fails because `chadrc.lua` is read-only.
Edit `nix/config/nvim/lua/chadrc.lua` instead.

## Performance: bwrap vs proot

nix-portable runs everything in a user namespace with **bwrap** when the
kernel allows it. Otherwise it falls back to **proot**, which works but slows
everything down, especially large C++ builds. Check a machine with:

```bash
unshare --user --map-root-user true && echo ok
```

Ubuntu 24.04 blocks this by default (`kernel.apparmor_restrict_unprivileged_userns=1`).
On a machine where you have sudo, `sudo sysctl kernel.apparmor_restrict_unprivileged_userns=0`
enables it (add it to `/etc/sysctl.d/` to keep it after reboot).

Two more limitations under proot, both handled by `activate.sh`:

- **Local builds that unpack a directory source fail** (`cp: setting
  permissions for 'source': No such file or directory`). Packages fetched
  prebuilt from a binary cache are fine. So `activate.sh` adds Numtide's cache
  (llm-agents/claude-code). In your own modules, prefer packages that are
  already cached over custom derivations. That's why the tmux theme is run from
  its fetched source instead of being wrapped with `mkTmuxPlugin`.
- Builders can write into nix-portable's fake root and leave a
  `/homeless-shelter` behind, which breaks every later build. `activate.sh`
  removes it and makes that root read-only before each run.

## SSH and git

The portable `$HOME` has no `~/.ssh`. Git uses the SSH agent: your desktop
agent locally, or one forwarded with `ssh -A` on remote machines. fish keeps a
stable `~/.ssh/agent.sock` link so tmux sessions survive reconnects.

## Export and removal

See `scripts/export.sh --help` (`--full` makes an offline bundle that includes
the store). Remove an env with `./activate.sh --uninstall`.
