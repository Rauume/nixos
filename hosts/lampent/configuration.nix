{
  hostname,
  ...
}:
{
  imports = [

    ./hardware-configuration.nix
    ../modules/common.nix
    ../modules/kde.nix
    ../modules/bigscreen.nix
    ../modules/tv-cec.nix
    ../modules/waydroid.nix
    ../modules/piper.nix
    ../modules/steam.nix
  ];

  # Set hostname
  networking.hostName = hostname;

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It‘s perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  system.stateVersion = "24.05";

  systemd.tpm2.enable = false;
  boot.initrd.systemd.tpm2.enable = false;

}
