{ ... }:

{
  flake.nixosModules._systems-role-desktop = {
    imports = [
      ./features/hyprland.nix
      ./features/input-remap.nix
      ./features/mouse-config.nix
      ./features/virtualisation.nix
      ./features/remote-access.nix
      ./features/syncthing.nix
      ./features/nix-ld.nix
      ./features/caelestia-grub.nix
      ./features/boot-splash.nix
    ];
  };
}
