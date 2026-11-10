{
  programs.starship = {
    enable = true;
    enableFishIntegration = true;
  };
  # Your host starship.toml, copied verbatim (Nerd Font symbols).
  xdg.configFile."starship.toml".source = ../config/starship.toml;
}
