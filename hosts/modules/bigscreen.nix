# Plasma Bigscreen: a 10-foot TV interface, driven by the TV remote over HDMI-CEC.
#
# Adds a "Plasma Bigscreen" session to the login screen alongside the normal
# Plasma (Wayland) session, and a "Plasma Bigscreen" launcher that swaps a
# running Plasma desktop into Bigscreen mode and back.
#
# The TV remote reaches Bigscreen as a virtual keyboard from tv-cec.nix, not
# through Bigscreen's own CEC support.
{
  pkgs,
  userConfig,
  ...
}:
{
  services.displayManager.sessionPackages = [ pkgs.kdePackages.plasma-bigscreen ];

  environment.systemPackages = with pkgs; [
    kdePackages.plasma-bigscreen
    kdePackages.plasma-nano # Runtime dependency of the Bigscreen shell, not pulled in by plasma6
  ];

  # Bigscreen's KDE Connect settings page, and a phone remote as a fallback
  # (opens TCP/UDP 1714-1764 in the firewall).
  programs.kdeconnect.enable = true;

  # uinput rule shipped by plasma-bigscreen, used by the input handler.
  services.udev.packages = [ pkgs.kdePackages.plasma-bigscreen ];

  # Asked for by upstream, for the input handler (game controllers).
  users.users.${userConfig.name}.extraGroups = [ "input" ];
}
