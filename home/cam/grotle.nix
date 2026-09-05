{ ... }: {
  imports = [
    ../modules/common.nix
    ../modules/easyeffects.nix
    ../modules/r2modman.nix
  ];

  home.sessionVariables.NH_FLAKE = "/home/cam/Documents/nixos/";

  # Enable home-manager
  programs.home-manager.enable = true;

  # Nicely reload system units when changing configs
  systemd.user.startServices = "sd-switch";

  # https://nixos.wiki/wiki/FAQ/When_do_I_update_stateVersion
  home.stateVersion = "24.05";

  # Disable warning for release checks
  # home.enableNixpkgsReleaseCheck = false;
}
