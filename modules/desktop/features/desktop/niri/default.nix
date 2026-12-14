{ inputs, ... }:

{
  flake.modules.homeManager.desktop-feature-niri = { pkgs, ... }:
    let
      zenFocusOrLaunch = pkgs.writeShellApplication {
        name = "zen-focus-or-launch";
        runtimeInputs = with pkgs; [ niri jq ];
        text = ''
          window_id=$(niri msg --json windows 2>/dev/null \
            | jq -r '.[] | select(.app_id == "zen-beta") | .id' \
            | head -1)
          if [ -n "$window_id" ]; then
            niri msg action focus-window --id "$window_id"
          else
            zen-beta
          fi
        '';
      };

      # xwayland-satellite (and Hyprland's Xwayland) make the 1440p Samsung
      # the X11 primary, so Wine games size themselves for it. Keep the
      # 32X3A OLED primary. Its connector comes from the compositor, so the
      # script follows the OLED to any port. Run at startup and keep
      # watching: when the OLED disconnects and returns (monitor sleep),
      # satellite loses track of it and leaves the Samsung primary until it
      # restarts.
      xwaylandPrimary = pkgs.writeShellApplication {
        name = "xwayland-primary";
        runtimeInputs = with pkgs; [ xrandr gnugrep coreutils jq ];
        text = ''
          main_connector() {
            if [ -n "''${NIRI_SOCKET:-}" ]; then
              niri msg --json outputs 2>/dev/null \
                | jq -r '[.[] | select(.model == "32X3A")][0].name // empty'
            else
              hyprctl -j monitors all 2>/dev/null \
                | jq -r '[.[] | select(.model == "32X3A")][0].name // empty'
            fi
          }
          while true; do
            out=$(main_connector || true)
            monitors=$(xrandr --listmonitors 2>/dev/null || true)
            if [ -n "$out" ] && grep -q " $out\$" <<<"$monitors" \
              && ! grep -q "^ *[0-9]*: +\*$out " <<<"$monitors"; then
              xrandr --output "$out" --primary 2>/dev/null || true
            fi
            sleep 2
          done
        '';
      };
    in
    {
      home.packages = [ zenFocusOrLaunch xwaylandPrimary ];

      # Linked file by file, so Nova's rules can sit beside config.kdl.
      xdg.configFile."niri" = {
        source = ./assets/niri;
        recursive = true;
      };
      # Included from config.kdl. Nova's home-manager module would link it to
      # ~/.config/nova, but Nova comes from its NixOS module here.
      xdg.configFile."niri/nova.kdl".source = "${inputs.nova-rebuild}/packaging/compositor/niri.kdl";
    };
}
