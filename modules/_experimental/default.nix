{ inputs, ... }:

{
  # Temporary/experimental packages live here.
  # Keep entries commented by default and enable only while testing.
  flake.modules.homeManager.experimental = { pkgs, ... }:
    let
      agents = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system};
    in
    {
      home.packages = [
        # Trying T3 Code, a desktop GUI for coding agents (Claude, Codex).
        # llm-agents has 0.1.16; nixpkgs is behind at 0.1.8.
        agents.t3code-desktop

        # pkgs.alacritty
        # pkgs.google-chrome

        # Nova Files is installed system-wide by programs.nova-files on RyzenShine.

        # Trying Dolphin and Thunar for comparison.
        # pkgs.kdePackages.dolphin
        # pkgs.thunar
      ];

    };
}
