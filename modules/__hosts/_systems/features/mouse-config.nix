{ pkgs, ... }:

{
  # ratbagd reprograms gaming mice (button maps, DPI) in their onboard memory.
  # Piper is its GUI. Used to turn the G502's sniper button into F13 for
  # Superwhisper dictation.
  services.ratbagd.enable = true;
  # libratbag 0.18 doesn't list the 046d:c547 Lightspeed receiver the G502
  # pairs with, so ratbagd ignores it. Add a match for it.
  services.ratbagd.package = pkgs.libratbag.overrideAttrs (old: {
    postInstall = (old.postInstall or "") + ''
      cat > $out/share/libratbag/logitech-lightspeed-c547.device <<'DEV'
      [Device]
      Name=Logitech Lightspeed mouse (c547 receiver)
      DeviceMatch=usb:046d:c547
      DeviceType=mouse
      Driver=hidpp20
      DEV
    '';
  });
  environment.systemPackages = [ pkgs.piper ];
}
