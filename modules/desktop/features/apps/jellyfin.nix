{ ... }:

{
  # Jellyfin desktop client only; it connects to a Jellyfin server elsewhere.
  # jellyfin-media-player is now an alias of this package.
  flake.modules.homeManager.apps-feature-jellyfin = { pkgs, ... }: {
    home.packages = [ pkgs.jellyfin-desktop ];
  };
}
