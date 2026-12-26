# TV <-> PC power and remote control over HDMI-CEC, using a Raspberry Pi Pico W
# wired to a spare HDMI port on the TV and running a modified impulse-cec
# (https://github.com/mkopec/impulse-cec), which speaks the Pulse-Eight protocol.
#
#   - TV turns on, or switches to the PC: the PC wakes (done by the Pico)
#   - TV turns off: the PC sleeps
#   - PC wakes: the TV turns on and switches to the PC
#   - TV remote: a virtual keyboard, for Plasma Bigscreen and everything else
#
# This replaces Bigscreen's own CEC support. Only one program can use the Pico,
# and two CEC devices for the same PC would compete for the TV.
#
# To use cec-client by hand, first run: sudo systemctl stop tv-cec
{
  config,
  lib,
  pkgs,
  ...
}:

let
  hdmiPort = 4; # TV port the PC is plugged into
  graceSeconds = 10; # TV must stay off this long before the PC sleeps

  sleepWithTv = true; # TV off -> PC sleeps
  tvOnAtResume = true; # PC wakes -> TV on, switched to the PC
  remoteKeys = true; # TV remote acts as a keyboard

  # Virtual keyboard: reads "down <CEC button code>" or "up" on stdin.
  tvCecKeys =
    pkgs.writers.writePython3Bin "tv-cec-keys"
      {
        libraries = [ pkgs.python3Packages.evdev ];
        flakeIgnore = [ "E501" ];
      }
      ''
        import os
        import select

        from evdev import UInput, ecodes as e

        KEYS = {
            "00": e.KEY_ENTER, "01": e.KEY_UP, "02": e.KEY_DOWN,
            "03": e.KEY_LEFT, "04": e.KEY_RIGHT,
            "0d": e.KEY_ESC, "91": e.KEY_ESC,  # Exit, Return
            "09": e.KEY_HOMEPAGE, "0a": e.KEY_HOMEPAGE,  # Menus open the home screen
            "0b": e.KEY_HOMEPAGE, "2c": e.KEY_HOMEPAGE,
            "44": e.KEY_PLAYCD, "45": e.KEY_STOPCD, "46": e.KEY_PAUSECD,
            "61": e.KEY_PLAYPAUSE, "48": e.KEY_REWIND, "49": e.KEY_FASTFORWARD,
            "4b": e.KEY_NEXTSONG, "4c": e.KEY_PREVIOUSSONG,
            "30": e.KEY_CHANNELUP, "31": e.KEY_CHANNELDOWN,
            "35": e.KEY_INFO, "51": e.KEY_SUBTITLE,
            "71": e.KEY_BLUE, "72": e.KEY_RED, "73": e.KEY_GREEN, "74": e.KEY_YELLOW,
        }
        for digit, key in enumerate([e.KEY_0, e.KEY_1, e.KEY_2, e.KEY_3, e.KEY_4,
                                     e.KEY_5, e.KEY_6, e.KEY_7, e.KEY_8, e.KEY_9]):
            KEYS[f"2{digit}"] = key

        # Let go of a key if the TV never says it was released.
        RELEASE_AFTER = 0.8

        ui = UInput({e.EV_KEY: sorted(set(KEYS.values()))}, name="TV remote (CEC)")
        held = None


        def send(key, value):
            ui.write(e.EV_KEY, key, value)
            ui.syn()


        pending = b""
        while True:
            ready, _, _ = select.select([0], [], [], RELEASE_AFTER if held else None)
            commands = ["up"]
            if ready:
                data = os.read(0, 4096)
                if not data:
                    break
                *lines, pending = (pending + data).split(b"\n")
                commands = [line.decode() for line in lines]
            for command in commands:
                key = None
                if command.startswith("down "):
                    code = command[5:]
                    key = KEYS.get(code)
                    if key is None:
                        print(f"No key for remote button {code}", flush=True)
                if held and held != key:
                    send(held, 0)
                    held = None
                if key and not held:
                    send(key, 1)
                    held = key
      '';

  tvCec = pkgs.writeShellApplication {
    name = "tv-cec";
    runtimeInputs = [
      pkgs.libcec
      pkgs.coreutils
      config.systemd.package
      tvCecKeys
    ];
    text = ''
      fifo=/run/tv-cec/commands
      rm -f "$fifo"
      mkfifo -m 600 "$fifo"
      exec 3<>"$fifo"
      exec 4< <(exec cec-client -t p -p ${toString hdmiPort} -o PC -d 8 /dev/tvcec <&3)
      ${if remoteKeys then "exec 5> >(exec tv-cec-keys)" else "exec 5>/dev/null"}

      deadline=0
      last=$SECONDS
      while true; do
        rc=0
        IFS= read -r -t 1 line <&4 || rc=$?
        now=$SECONDS

        if (( rc > 0 && rc <= 128 )); then
          echo "cec-client exited"
          exit 1
        fi

        # A jump in time means the PC was asleep: forget anything older.
        if (( now - last > 5 )); then
          deadline=0
          last=$now
          continue
        fi
        last=$now

        if (( rc == 0 )); then
          case "$line" in
            *">> 0"[48b]":44:"*)
              code=''${line##*:44:}
              echo "down ''${code:0:2}" >&5
              ;;
            *">> 0"[48b]":45"*)
              echo "up" >&5
              ;;
            *">> 0f:36"*)
              if (( ${if sleepWithTv then "1" else "0"} && deadline == 0 )); then
                echo "TV turned off, sleeping in ${toString graceSeconds}s"
                deadline=$(( now + ${toString graceSeconds} ))
              fi
              ;;
            *">> 0f:80:"* | *">> 0f:86:"* | *">> 0f:82:"*)
              if (( deadline > 0 )); then
                echo "TV is back on, staying awake"
                deadline=0
              fi
              ;;
          esac
        fi

        if (( deadline > 0 && now >= deadline )); then
          deadline=0
          echo "Suspending"
          systemctl suspend --check-inhibitors=yes || echo "Suspend was blocked"
        fi
      done
    '';
  };
in
{
  environment.systemPackages = [ pkgs.libcec ];
  boot.kernelModules = lib.mkIf remoteKeys [ "uinput" ];

  services.udev.extraRules = ''
    # Let the Pico wake the PC
    ACTION=="add", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{idVendor}=="2e8a", ATTR{idProduct}=="1000", ATTR{power/wakeup}="enabled"
    # Stable name, and start the service when it is plugged in
    SUBSYSTEM=="tty", ATTRS{idVendor}=="2e8a", ATTRS{idProduct}=="1000", SYMLINK+="tvcec", TAG+="systemd", ENV{SYSTEMD_WANTS}+="tv-cec.service", ENV{ID_MM_DEVICE_IGNORE}="1"
    # Hide kernel CEC devices (e.g. a USB-C to HDMI adapter) from users. Otherwise
    # Bigscreen opens them and answers the TV too, even with CEC off in its settings.
    SUBSYSTEM=="cec", OWNER="root", GROUP="root", MODE="0600", TAG-="uaccess"
  '';

  systemd.services.tv-cec = {
    description = "TV power and remote control over HDMI-CEC";
    bindsTo = [ "dev-tvcec.device" ];
    after = [ "dev-tvcec.device" ];
    serviceConfig = {
      ExecStart = lib.getExe tvCec;
      RuntimeDirectory = "tv-cec";
      Restart = "always";
      RestartSec = 5;
    };
  };

  systemd.services.tv-cec-resume = lib.mkIf tvOnAtResume {
    description = "Turn the TV on after the PC wakes";
    wantedBy = [ "suspend.target" ];
    after = [ "suspend.target" ];
    serviceConfig.Type = "oneshot";
    script = ''
      fifo=/run/tv-cec/commands
      [ -p "$fifo" ] || exit 0
      echo "on 0" > "$fifo"
      sleep 5
      echo "as" > "$fifo"
    '';
  };
}
