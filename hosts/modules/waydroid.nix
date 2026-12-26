# Waydroid running Android TV, for TV apps in Plasma Bigscreen.
#
# Uses the WayDroid-ATV images rather than the stock phone/tablet ones.
# https://github.com/supechicken/waydroid-androidtv-builds
#
# The images' ARM translation is turned off below, so only apps with x86 or no
# native code work. That rules out Spotify for TV, which is ARM-only.
#
# The images are pinned here and set up at boot. What can't be declared is
# Android's own state in ~/.local/share/waydroid, i.e. the Google account and
# installed apps. Once per machine:
#   1. waydroid show-full-ui
#   2. Register the device with Google, using the ID printed by this at
#      https://www.google.com/android/uncertified, then wait a few minutes and
#      restart with `waydroid session stop`:
#        sudo waydroid shell -- sh -c "sqlite3 /data/data/*/*/gservices.db 'select * from main where name = \"android_id\";'"
#   3. Sign in to the Play Store and install apps. Waydroid creates a launcher
#      for each one, so they then show up in Bigscreen.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  # To update, take the filename and id (SHA-256) of the newest build from
  #   https://waydroid-atv.github.io/ota/a16-tv/system/lineage/waydroid_x86_64/GAPPS.json
  #   https://waydroid-atv.github.io/ota/a16-tv/vendor/waydroid_x86_64/MAINLINE.json
  fetchImage =
    kind: filename: sha256:
    pkgs.fetchurl {
      name = filename;
      url = "https://sourceforge.net/projects/waydroid-atv/files/images/${kind}/waydroid_tv_x86_64/${filename}/download";
      inherit sha256;
    };

  systemZip =
    fetchImage "system" "lineage-23.0-20260403-GAPPS-waydroid_tv_x86_64-system.zip"
      "ddf5995f9104fe7164ad326def8bbed5cbf6340b55da5012e240b5855c44953b";
  vendorZip =
    fetchImage "vendor" "lineage-23.0-20260403-MAINLINE-waydroid_tv_x86_64-vendor.zip"
      "8b8b176c7d3b34719889f3c891d86b98af8dbbb2f737a970e89302fa3d0cf077";

  images =
    pkgs.runCommand "waydroid-androidtv-images"
      {
        nativeBuildInputs = [ pkgs.unzip ];
        preferLocalBuild = true;
      }
      ''
        mkdir $out
        unzip ${systemZip} system.img -d $out
        unzip ${vendorZip} vendor.img -d $out
      '';

  extraProps = pkgs.writeText "waydroid-extra.prop" ''
    # Skip the first-boot "pair your Bluetooth remote" screen
    atv.setup.bt_remote_pairing=false
    # No ARM translation, and only offer x86 to apps and the Play Store
    ro.dalvik.vm.native.bridge=0
    ro.enable.native.bridge.exec=0
    ro.product.cpu.abilist=x86_64,x86
    ro.product.cpu.abilist64=x86_64
    ro.product.cpu.abilist32=x86
  '';
in
{
  virtualisation.waydroid = {
    enable = true;
    # Waydroid prefers iptables-legacy, which current kernels no longer support
    # (CONFIG_NETFILTER_XTABLES_LEGACY is off), leaving Android without network.
    # Use plain iptables (the nft backend) instead. Not waydroid-nftables: its
    # separate table can't override Docker's default drop on forwarded traffic.
    package = pkgs.waydroid.overrideAttrs (old: {
      postPatch = (old.postPatch or "") + ''
        substituteInPlace data/scripts/waydroid-net.sh \
          --replace-fail "command -v iptables-legacy" "command -v iptables" \
          --replace-fail "command -v ip6tables-legacy" "command -v ip6tables"
      '';
    });
  };

  # Waydroid uses images found here instead of downloading its own.
  environment.etc."waydroid-extra/images".source = images;

  # Regenerates Waydroid's config on every boot, and when the images change.
  systemd.services.waydroid-init = {
    description = "Set up Waydroid with the Android TV images";
    requiredBy = [ "waydroid-container.service" ];
    before = [ "waydroid-container.service" ];
    restartTriggers = [ images ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      ${lib.getExe config.virtualisation.waydroid.package} init
      # init rewrites this file each time, so these lines never accumulate.
      cat ${extraProps} >> /var/lib/waydroid/waydroid_base.prop
    '';
  };
}
