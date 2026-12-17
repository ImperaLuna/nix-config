{ ... }:

{
  flake.modules.homeManager.desktop-feature-hyprland = { pkgs, ... }:
    let
      # Hyprland's Xwayland makes the 1440p Samsung the X11 primary, so Wine
      # games size themselves for it. Keep the 32X3A OLED primary. Its
      # connector comes from hyprctl, so the script follows the OLED to any
      # port. Started from hyprland.lua and keeps watching, because the OLED
      # can disconnect and return (monitor sleep).
      xwaylandPrimary = pkgs.writeShellApplication {
        name = "xwayland-primary";
        runtimeInputs = with pkgs; [ xrandr gnugrep coreutils jq ];
        text = ''
          while true; do
            out=$(hyprctl -j monitors all 2>/dev/null \
              | jq -r '[.[] | select(.model == "32X3A")][0].name // empty' || true)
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
      home.packages = [ xwaylandPrimary ];
      xdg.configFile."hypr".source = ./assets/hypr;
    };
}
