{ config, lib, pkgs, ... }:
let
  cfg = config.portable.neovim;

  # LSP servers, formatters and linters your NvChad config uses. They go on the
  # wrapped nvim's PATH (first), not on the global PATH.
  editorTools = [
    pkgs.lua-language-server
    cfg.clangTools # clangd + clang-format
    pkgs.pyright
    pkgs.asm-lsp
    pkgs.stylua
    pkgs.black
    pkgs.luajitPackages.luacheck
  ] ++ cfg.extraTools;

  # What lazy.nvim / treesitter / mason need to do their job. Appended to PATH
  # (last), so the host's or a project's compiler/python still wins.
  fallbackTools = with pkgs; [
    gcc
    tree-sitter
    git
    curl
    unzip
    gnutar
    gzip
    ripgrep
    fd
    nodejs
    python3
  ];

  nvim = pkgs.symlinkJoin {
    name = "nvim-portable";
    paths = [ pkgs.neovim ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/nvim \
        --prefix PATH : ${lib.makeBinPath editorTools} \
        --suffix PATH : ${lib.makeBinPath fallbackTools}
    '';
  };
in
{
  options.portable.neovim = {
    clangTools = lib.mkOption {
      type = lib.types.package;
      default = pkgs.clang-tools;
      description = ''
        clangd/clang-format used by nvim. Projects should match their compiler,
        e.g. pkgs.llvmPackages_20.clang-tools for a clang-20 build.
      '';
    };
    extraTools = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = [ ];
      description = "Extra LSP servers/formatters to put on nvim's PATH.";
    };
  };

  config = {
    home.packages = [ nvim ];
    home.sessionVariables = {
      EDITOR = "nvim";
      VISUAL = "nvim";
    };

    # NvChad config (plugins are downloaded by lazy.nvim on first start).
    xdg.configFile."nvim" = {
      source = ../config/nvim;
      recursive = true;
    };

    # lazy.nvim's lockfile lives in the data dir (the config is read-only).
    # Seed it once with the pinned versions so plugins install at those commits.
    home.activation.nvimLazyLock = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      lock="${config.xdg.dataHome}/nvim/lazy-lock.json"
      if [ ! -f "$lock" ]; then
        run mkdir -p "$(dirname "$lock")"
        run install -m 644 ${../config/nvim/lazy-lock.json} "$lock"
      fi
    '';
  };
}
