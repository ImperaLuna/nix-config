{ ... }:

{
  flake.modules.homeManager.apps-feature-qbittorrent = { pkgs, ... }: {
    home.packages = [ pkgs.qbittorrent ];
  };
}
