{ lib, pkgs, inputs, config, ... }:

let
  sddmSessionDir = pkgs.runCommand "sddm-sessions" { } ''
    mkdir -p "$out/share/wayland-sessions" "$out/share/xsessions"
    cp -RL ${config.services.displayManager.sessionData.desktops}/share/wayland-sessions/. "$out/share/wayland-sessions/"
    cp -RL ${config.services.displayManager.sessionData.desktops}/share/xsessions/. "$out/share/xsessions/"
    rm -f "$out/share/wayland-sessions/hyprland.desktop"
    chmod u+w "$out/share/wayland-sessions/hyprland-uwsm.desktop"
    substituteInPlace "$out/share/wayland-sessions/hyprland-uwsm.desktop" \
      --replace-fail 'Name=Hyprland (uwsm-managed)' 'Name=Hyprland'
  '';

  # The SDDM login screen's theme from qylock.
  qylockTheme = "pixel-dusk-city";

  qylockSddmTheme = pkgs.stdenvNoCC.mkDerivation {
    pname = "qylock-sddm-theme";
    version = "unstable-2026-04-09";
    src = inputs.qylock;
    dontBuild = true;

    installPhase = ''
      mkdir -p "$out/share/sddm/themes/qylock"
      cp -r themes/${qylockTheme}/* "$out/share/sddm/themes/qylock/"
      chmod -R u+w "$out/share/sddm/themes/qylock"
      substituteInPlace "$out/share/sddm/themes/qylock/Main.qml" \
        --replace-fail 'property string uName:  model.realName || model.name || ""' \
                       'property string uName:  model.name || ""'
    '';
  };

  # The desktop's cursor, from the Home Manager cursor feature.
  greeterCursor = config.home-manager.users.imperaluna.home.pointerCursor;
in
{
  imports = [
    ../common.nix
    # Nova's own NixOS module: Nova, its user unit, the packages of the
    # features that are on, and the system parts home-manager can't install
    # (udev rules for device batteries, upower, gpu-screen-recorder's helper).
    inputs.nova-rebuild.nixosModules.default
    # nova-bench's cache-dropping helper and its test folder root.
    inputs.nova-bench.nixosModules.default
  ];

  programs.nova = {
    enable = true;
    # Nova Files (the standalone app), default for folders. Nova's module
    # imports Nova Files' own module and installs it in this mode; `full`
    # adds what its extras need (video thumbnails, drives via udisks2).
    features.nova-files = {
      enable = true;
      mode = "full";
    };
  };

  # Nova Files is the picker of other apps' Open and Save dialogs.
  programs.nova-files = {
    filePicker.enable = true;
    filePicker.desktops = [ "hyprland" ];
  };

  programs.nova-bench = {
    enable = true;
    user = "imperaluna";
  };

  # nova-bench's sudo helper fails where sudo is blocked (the Claude desktop
  # app sets no-new-privileges). Touching /run/nova-bench/drop starts a root
  # oneshot that drops the page cache instead.
  systemd.tmpfiles.rules = [
    "d /run/nova-bench 0755 imperaluna users -"
    # Owner of the /mnt/data drive root, so it is writable without sudo.
    "d /mnt/data 0755 imperaluna users -"
  ];
  systemd.paths.nova-drop-caches = {
    wantedBy = [ "multi-user.target" ];
    pathConfig.PathModified = "/run/nova-bench/drop";
  };

  # The picker is the standalone Nova Files backend ("novafiles"), with GTK as
  # the fallback. Nova's features.files sets "nova;gtk" at the same priority,
  # so force it.
  xdg.portal.config.hyprland."org.freedesktop.impl.portal.FileChooser" =
    lib.mkForce "novafiles;gtk";

  # nova-rebuild and nova-bench are private repos. `upgrade` fetches them with
  # gh's token, but `sudo nixos-rebuild` and nixos-apply evaluate as root,
  # and Nix caches fetches per user, so root has to download them itself.
  # Without a token GitHub answers 404. Root reads its token from a file
  # kept out of the repo and the store. Users can't read it, and Nix skips
  # an unreadable `!include`, so their own nix commands are unaffected.
  # One-time setup: a fine-grained token with Contents: read on Nova and
  # nova-benchmark, then:
  #   echo 'access-tokens = github.com=<token>' |
  #     sudo install -Dm600 /dev/stdin /var/lib/secrets/nix-access-tokens.conf
  nix.extraOptions = ''
    !include /var/lib/secrets/nix-access-tokens.conf
  '';

  programs.nh.flake = "/home/imperaluna/nix-config";

  # Let agents apply this repo, roll back, clean the store and restart units
  # without a password. Arguments are pinned so only these exact forms match.
  security.sudo.extraRules = [{
    users = [ "imperaluna" ];
    commands = map (command: { inherit command; options = [ "NOPASSWD" ]; }) [
      "/run/current-system/sw/bin/nixos-rebuild switch --flake /home/imperaluna/nix-config"
      "/run/current-system/sw/bin/nixos-rebuild switch --rollback"
      "/run/current-system/sw/bin/nh clean all --keep-since 7d --keep 3"
      "/run/current-system/sw/bin/systemctl restart *"
      "/run/current-system/sw/bin/systemctl reset-failed *"
    ];
  }];

  # The Claude desktop app runs in a bwrap FHS env that sets no_new_privs,
  # so sudo can't work from it. These units run the same commands as root,
  # and polkit lets imperaluna start only them, with `systemctl start`.
  # Output goes to the journal and to /var/log/<unit>.log, because bwrap
  # also drops the wheel group that grants journal access.
  systemd.services = builtins.mapAttrs (name: args: {
    description = "nixos-rebuild ${args}";
    path = [ config.nix.package pkgs.git ];
    serviceConfig.Type = "oneshot";
    script = ''
      set -o pipefail
      # libgit2 refuses a repo root doesn't own, unless SUDO_UID names the
      # owner. sudo sets it, so do the same here. Use imperaluna's uid,
      # not the repo's owner, so the unit fails if the repo changes owner.
      export SUDO_UID=$(id -u imperaluna)
      ${config.system.build.nixos-rebuild}/bin/nixos-rebuild ${args} 2>&1 | tee /var/log/${name}.log
    '';
    # Switching would otherwise restart the unit that is doing the switch.
    restartIfChanged = false;
    stopIfChanged = false;
  }) {
    nixos-apply = "switch --flake /home/imperaluna/nix-config";
    nixos-rollback = "switch --rollback";
  } // {
    # Started by systemd.paths.nova-drop-caches, next to programs.nova-bench.
    # Benchmarks touch the trigger file often, sometimes from parallel runs.
    # Turn off the start limit so systemd doesn't fail this unit (and its
    # path unit) after 5 starts in 10 s.
    nova-drop-caches = {
      unitConfig.StartLimitIntervalSec = 0;
      serviceConfig.Type = "oneshot";
      script = "sync; echo 3 > /proc/sys/vm/drop_caches";
    };

    # The boot splash runs on the firmware framebuffer (card0) until the
    # Nvidia driver loads and replaces it with card1. If SDDM starts in
    # between, the greeter loses its screen and restarts, asking for the
    # password twice. SDDM starts after Plymouth quits, so hold the quit
    # until the Nvidia card is there and the spinner covers the wait.
    # After 15 s Plymouth quits anyway.
    plymouth-quit.serviceConfig.ExecStartPre = [
      "-${config.systemd.package}/bin/udevadm wait --timeout=15 /dev/dri/by-path/pci-0000:01:00.0-card"
    ];
  };

  security.polkit.extraConfig = ''
    polkit.addRule(function (action, subject) {
      if (action.id == "org.freedesktop.systemd1.manage-units" &&
          subject.user == "imperaluna" &&
          action.lookup("verb") == "start" &&
          ["nixos-apply.service", "nixos-rollback.service"].indexOf(action.lookup("unit")) >= 0) {
        return polkit.Result.YES;
      }
    });
  '';

  programs.steam.enable = true;
  # Nova's screen recording (NVENC); the module adds the KMS capture helper.
  programs.gpu-screen-recorder.enable = true;
  services.gnome.gnome-keyring.enable = true;
  security.pam.services.sddm.enableGnomeKeyring = true;
  security.pam.services.login.enableGnomeKeyring = true;
  hardware.bluetooth.enable = true;

  # ===================================================================
  # PERIPHERALS
  # ===================================================================
  services.fwupd.enable = true; # Lets you update firmware for devices (BIOS/docks/etc.)
  services.udisks2.enable = true; # Lets file managers mount/unmount USB drives
  services.gvfs.enable = true; # Makes external/network drives show up nicely in GUI apps

  # ===================================================================
  # NETWORKING
  # ===================================================================
  networking = {
    hostName = "RyzenShine";
    networkmanager.enable = true;
  };

  # ===================================================================
  # USERS
  # ===================================================================
  users.users.imperaluna = {
    isNormalUser = true;
    description = "Rares Brezeanu";
    extraGroups = [ "networkmanager" "wheel" "input" "libvirtd" ];
    shell = pkgs.zsh;
    # Start user services at boot, before login (claude-remote-control).
    linger = true;
  };

  # ===================================================================
  # STORAGE
  # ===================================================================
  # The SK hynix SSD, which held Windows, is one ext4 partition labelled
  # "data". nofail keeps boot going if the drive is missing. It sits under
  # /mnt because Nova Files hides internal drives mounted anywhere outside
  # /media, /run/media and /mnt.
  fileSystems."/mnt/data" = {
    device = "/dev/disk/by-label/data";
    fsType = "ext4";
    options = [ "nofail" ];
  };

  # ===================================================================
  # BOOT
  # ===================================================================
  boot.loader = {
    timeout = 5;
    systemd-boot.enable = false;
    # GRUB installs to /EFI/NixOS-boot and adds its own firmware boot entry.
    efi.canTouchEfiVariables = true;
    grub = {
      enable = true;
      efiSupport = true;
      device = "nodev";
      caelestia.enable = true;
      configurationLimit = 5;
      # The main screen is the 4K OLED. 2560x1440 on it came out
      # scaled and odd, so ask for native 4K first. GRUB takes the first mode
      # the GPU firmware offers, so 1440p still covers the times only the
      # 27-inch Samsung is awake.
      # The RTX 4060's GOP offers nothing above 1920x1080 (GRUB `videoinfo`,
      # 2026-11-15), although the 4K OLED's EDID prefers 3840x2160. 1080p
      # scales by exactly 2 on the OLED, so it stays sharp. Without this,
      # `auto` can land on 1024x768, which is 4:3 and looks stretched.
      gfxmodeEfi = "1920x1080,auto";
      # Firmware settings left, NixOS in the middle as the default,
      # generations right. The default is an index, so it moves when an
      # extra entry is added.
      extraEntriesBeforeNixOS = true;
      default = 1;
      extraEntries = ''
        # Reboots into the BIOS setup, like Limine's firmware entry did.
        menuentry "UEFI Firmware Settings" --class firmware {
          fwsetup
        }
      '';
    };
  };

  # Plymouth "loader" splash over the boot log. It starts on the firmware
  # framebuffer and the Nvidia driver takes over in stage 2. Loading Nvidia
  # in the initrd instead adds 160 MB of driver and firmware to each initrd,
  # more than the 1 GB ESP holds for 5 generations.
  boot.splash.enable = true;

  # Boots this config through GRUB in QEMU, to try boot menu changes first:
  # `nix build .#nixosConfigurations.RyzenShine.config.system.build.vmWithBootLoader`.
  virtualisation.vmVariantWithBootLoader.virtualisation = {
    memorySize = 4096;
    resolution = { x = 1920; y = 1080; };
  };

  # DELAY_INIT quirk for SteelSeries Arctis Nova 5X (1038:2253) — 6.18.x regression
  # where the USB audio control interface times out during enumeration.
  boot.kernelParams = [ "usbcore.quirks=1038:2253:0x40" ];
  boot.extraModprobeConfig = "options kvm_amd nested=1";

  # ===================================================================
  # GPU — nvidia proprietary driver
  # ===================================================================
  services.xserver.videoDrivers = [ "nvidia" ];
  # sddmSessionDir above hides the plain Hyprland entry so only the
  # recommended UWSM one is offered.
  services.displayManager.defaultSession = "hyprland-uwsm";
  services.displayManager.sddm = {
    enable = true;
    wayland.enable = true;
    # The default weston kiosk shell stacks every greeter window on one
    # output, so the login box can land on a screen that is asleep. The
    # 27-inch Samsung can also wake after the greeter starts, and that hotplug
    # crashed kiosk-shell (SIGSEGV), leaving both screens black. KWin gives
    # each screen its own greeter and handles outputs that appear later.
    wayland.compositor = "kwin";
    theme = "${qylockSddmTheme}/share/sddm/themes/qylock";
    settings = {
      # The theme's video background goes blank when Qt hands VA-API frames
      # to the GPU ("vaExportSurfaceHandle failed" on nvidia-vaapi-driver).
      # Decode in software and upload frames from CPU memory instead.
      General.GreeterEnvironment = "QT_FFMPEG_DECODING_HW_DEVICE_TYPES=none,QT_DISABLE_HW_TEXTURES_CONVERSION=1";
      Wayland.SessionDir = "${sddmSessionDir}/share/wayland-sessions";
      X11.SessionDir = "${sddmSessionDir}/share/xsessions";
      # Weston drew its own pointer. KWin needs a cursor theme, and without
      # one the pointer is invisible. Use the desktop's Carbonfox cursor.
      Theme.CursorTheme = greeterCursor.name;
      Theme.CursorSize = greeterCursor.size;
    };
    extraPackages = with pkgs.qt6; [
      qt5compat
      qtdeclarative
      qtmultimedia
      qtsvg
    ];
  };

  hardware.nvidia = {
    modesetting.enable = true;
    powerManagement.enable = true;
    nvidiaSettings = false;
    open = false;
    # Pinned to 620.73.04. Since 620.85.02 (nixpkgs 2026-12-16) web views
    # segfault inside libnvidia-eglcore while setting up GPU drawing: Steam's
    # webhelper, Ferdium, Jellyfin, WebKitGTK. Hashes copied from nixpkgs
    # 9166c1c. Go back to nvidiaPackages.stable once a newer driver fixes it.
    package = config.boot.kernelPackages.nvidiaPackages.mkDriver {
      version = "620.73.04";
      sha256_64bit = "sha256-tfLi1dqENbMlOTBAFbib9+si/grsjNaQW3puip+bjxs=";
      sha256_aarch64 = "sha256-45QZFS3Hs9hN4tKRrfmripADVpZQqksB7pAEZaS+XkA=";
      openSha256 = "sha256-+GPU2bXC/QWZTt0eH3dTvI0bMAta1GCdU2WFI4E4LWE=";
      settingsSha256 = "sha256-Wrv0F7Eo9X/0Xv5DclI9aIe3FcRtbu9okQJuWBjL8es=";
      persistencedSha256 = "sha256-QOndl1q7veD5aB6AfEe0/K2QHR8+ftLsei/aQrUCN3Q=";
    };
  };

  # GPU acceleration + 32-bit support (required for Steam/games)
  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };

  # ===================================================================
  # AUDIO
  # ===================================================================
  # Udev rules for USB peripherals.
  services.udev.extraRules = ''
    # Disable USB autosuspend for the SteelSeries Arctis Nova 5X dongle to
    # prevent the 2-3 second audio dropout caused by the kernel suspending the
    # USB device and it re-enumerating.
    ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="1038", ATTR{idProduct}=="2253", ATTR{power/autosuspend}="-1"
  '';

  # headsetcontrol sets the Nova 5X auto-off timer (headsetcontrol -i 0 = never).
  # Its udev rules give the logged-in user access to the dongle's hidraw device.
  # The cursor theme goes under /run/current-system/sw/share/icons, where
  # the greeter's KWin looks for it.
  environment.systemPackages = [ pkgs.headsetcontrol greeterCursor.package ];
  services.udev.packages = [ pkgs.headsetcontrol ];

  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    wireplumber.enable = true;
  };

  # ===================================================================
  # SESSION ENVIRONMENT
  # ===================================================================
  environment.sessionVariables = {
    OBSIDIAN_VAULT = "/home/imperaluna/Obsidian/Rares's Vault";
    TERMINAL = "ghostty";          # launcher uses this for Terminal=true desktop entries
    WLR_NO_HARDWARE_CURSORS = "1";  # fixes invisible cursor on nvidia+wayland
    NIXOS_OZONE_WL = "1";           # native wayland for electron apps
  };

  # ===================================================================
  # FIREWALL
  # ===================================================================
  # Media stack, temporary until it moves to the NAS. Remove all of these then.
  networking.firewall.allowedTCPPorts = [ 8096 5055 443 ];  # Jellyfin web and apps, Seerr for TV apps like Wholphin, Caddy HTTPS for *.home.brezeanu.dev
  networking.firewall.allowedUDPPorts = [ 7359 ];  # Jellyfin discovery on the LAN
  # Rootless Docker can only publish ports from this number up. Lowered from 1024 so Caddy can take 443.
  boot.kernel.sysctl."net.ipv4.ip_unprivileged_port_start" = 443;
  # Jellyfin uses the GPU, and the NVIDIA driver creates it a few seconds after
  # Docker starts. Without this wait, Jellyfin can't start at boot and Docker doesn't retry.
  systemd.user.services.docker.serviceConfig.ExecStartPre =
    "${pkgs.bash}/bin/bash -c 'for i in {1..60}; do [ -e /dev/dri/renderD128 ] && exit 0; ${pkgs.coreutils}/bin/sleep 1; done'";
  # networking.firewall.enable = false;

  # ===================================================================
  # STATE VERSION - DO NOT CHANGE
  # ===================================================================
  system.stateVersion = "25.11";
}
