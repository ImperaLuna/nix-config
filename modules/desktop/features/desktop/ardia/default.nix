{ inputs, ... }:

{
  flake.modules.homeManager.desktop-feature-ardia = { pkgs, ... }:
    let
      ardia = inputs.ardia.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs (old: {
        # Chromium picks its secret backend from XDG_CURRENT_DESKTOP, and
        # Hyprland is unrecognised, so it would encrypt passwords and cookies
        # with a fixed key. Patched into the browser's own exec line because
        # `ardia` also runs CLI commands (`ardia mcp`, `ardia tabs`), and a
        # wrapper that puts a flag first stops the launcher spotting those.
        postInstall = (old.postInstall or "") + ''
          substituteInPlace "$out/lib/ardia/ardia-launch" \
            --replace-fail 'exec "$browser" "$@"' \
              'exec "$browser" --password-store=gnome-libsecret "$@"'
        '';
      });
    in
    {
      home.packages = [ ardia ];
    };
}
