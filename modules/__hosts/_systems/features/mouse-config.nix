{ pkgs, ... }:

{
  # ratbagd reprograms gaming mice (button maps, DPI) in their onboard memory.
  # Piper is its GUI. Used to turn the G502's sniper button into F13 for
  # Superwhisper dictation.
  services.ratbagd.enable = true;
  environment.systemPackages = [ pkgs.piper ];
}
