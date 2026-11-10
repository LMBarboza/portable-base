{
  description = "portable-base: personal shell/editor setup shared by every portable project env";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    llm-agents = {
      url = "github:numtide/llm-agents.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, home-manager, llm-agents, ... }:
    let
      # Read from the environment that activate.sh sets up; needs --impure.
      requireEnv = name:
        let value = builtins.getEnv name;
        in if value == "" then
          throw ''
            Environment variable '${name}' is empty while evaluating the flake.
            Run the environment through ./activate.sh (it sets USER, PORTABLE_HOME
            and PORTABLE_REPO).
          ''
        else
          value;

      mkPkgs = system:
        import nixpkgs {
          inherit system;
          config.allowUnfree = true;
          overlays = [ llm-agents.overlays.shared-nixpkgs ];
        };

      # Builds the Home Manager configuration of a portable env: this base plus
      # the project's own modules. Project flakes call this (see template/).
      mkEnv = { modules ? [ ], extraSpecialArgs ? { } }:
        home-manager.lib.homeManagerConfiguration {
          pkgs = mkPkgs builtins.currentSystem;
          extraSpecialArgs = {
            username = requireEnv "USER";
            homeDir = requireEnv "PORTABLE_HOME";
          } // extraSpecialArgs;
          modules = [ self.homeManagerModules.default ] ++ modules;
        };
    in
    {
      homeManagerModules.default = import ./modules;

      lib = { inherit mkEnv mkPkgs; };

      # The base on its own, so this repo is also a usable env (./activate.sh).
      homeConfigurations.config = mkEnv { };
    };
}
