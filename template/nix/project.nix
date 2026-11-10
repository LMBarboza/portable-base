# Everything specific to this project. It is a Home Manager module merged on
# top of portable-base, so any Home Manager option works here.
{ config, lib, pkgs, ... }:
{
  home.packages = with pkgs; [
    # cmake
    # ninja
  ];

  home.sessionVariables = {
    # MY_VAR = "value";
  };

  # Extra fish setup for this project (functions, abbreviations, ...).
  programs.fish.interactiveShellInit = ''
  '';

  # clangd/clang-format used by nvim; match the project's compiler version.
  # portable.neovim.clangTools = pkgs.llvmPackages_20.clang-tools;
  # portable.neovim.extraTools = [ pkgs.cmake-language-server ];
}
