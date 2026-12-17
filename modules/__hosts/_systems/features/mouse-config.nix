{ pkgs, ... }:

{
  # ratbagd reprograms gaming mice (button maps, DPI) in their onboard memory.
  # Piper is its GUI. Used to turn the G502's sniper button into F13 for
  # Superwhisper dictation.
  services.ratbagd.enable = true;
  # libratbag 0.18 doesn't know the G502 X Plus, corded (046d:c095) or on its
  # Lightspeed receiver (046d:c547), so ratbagd ignores it. Add a match.
  services.ratbagd.package = pkgs.libratbag.overrideAttrs (old: {
    postInstall = (old.postInstall or "") + ''
      cat > $out/share/libratbag/logitech-g502-x-plus.device <<'DEV'
      [Device]
      Name=Logitech G502 X Plus
      DeviceMatch=usb:046d:c095;usb:046d:c547
      DeviceType=mouse
      Driver=hidpp20
      DEV
    '';
  });
  environment.systemPackages = [ pkgs.piper ];
}
