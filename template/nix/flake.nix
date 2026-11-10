{
  description = "@NAME@: portable env";

  # Your shell/editor setup. After changing portable-base, pull it in with
  #   ./activate.sh --upgrade=base
  inputs.base.url = "@BASE_URL@";

  outputs = { base, ... }: {
    homeConfigurations.config = base.lib.mkEnv {
      modules = [ ./project.nix ];
    };
  };
}
