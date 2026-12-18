{ inputs, ... }:

{
  flake.modules.homeManager.apps-feature-stremio = { pkgs, ... }:
  let
    # Pinned in flake.nix (nixpkgs-stremio); see the note there.
    stremioPkgs = import inputs.nixpkgs-stremio {
      inherit (pkgs.stdenv.hostPlatform) system;
      config.allowUnfree = true;
    };

    trackerList = ''module.exports = [ "http://tracker.opentrackr.org:1337/announce", "http://tracker.tritan.gg:8080/announce", "http://tracker.renfei.net:8080/announce", "http://tracker.qu.ax:6969/announce", "http://tracker.dhitechnical.com:6969/announce", "http://t.overflow.biz:6969/announce", "http://bittorrent-tracker.e-n-c-r-y-p-t.net:1337/announce", "http://004430.xyz:80/announce", "http://tracker2.dler.org:80/announce", "http://tracker.dler.org:6969/announce", "http://tracker.dler.com:6969/announce", "http://tracker.bt4g.com:2095/announce", "http://tracker.waaa.moe:6969/announce", "http://tracker.skyts.net:6969/announce", "http://tr.nyacat.pw:80/announce", "udp://tracker.opentrackr.org:1337/announce", "udp://tracker.qu.ax:6969/announce", "udp://tracker.dler.org:6969/announce", "udp://opentracker.io:6969/announce", "udp://explodie.org:6969/announce" ];'';

    stremioSource = stremioPkgs.stremio-linux-shell.src;

    # Each patch is skipped with a warning when upstream's server.js no longer
    # matches, so a Stremio update can't fail the whole system rebuild.
    patchStremioServer = pkgs.writeText "patch-stremio-server.js" ''
      const fs = require("fs");

      const serverPath = process.argv[2];
      let source = fs.readFileSync(serverPath, "utf8");
      const skip = (what) =>
        console.warn("warning: stremio: " + what + " not found in server.js, leaving it unpatched");

      const trackerModulePattern =
        /module\.exports = \[ (?:"(?:https?|udp):\/\/[^"\n]+\/announce"(?:, )?)+ \];/g;
      const trackerMatches = Array.from(source.matchAll(trackerModulePattern));
      if (trackerMatches.length === 1) {
        source = source.replace(trackerMatches[0][0], ${builtins.toJSON trackerList});
      } else {
        skip("a single tracker list (found " + trackerMatches.length + ")");
      }

      // Patch only the inner array so it works whether or not upstream wraps
      // the linux paths in asLinuxPaths() for flatpak discovery.
      const mpvPath = '[ "/usr/bin/mpv" ]';
      if (source.split(mpvPath).length === 2) {
        source = source.replace(mpvPath, '[ process.env.MPV_BIN || "/usr/bin/mpv" ]');
      } else {
        skip("a single mpv path");
      }

      fs.writeFileSync(serverPath, source);
    '';

    stremioMpv = pkgs.writeShellApplication {
      name = "stremio-mpv";
      text = ''
        exec ${pkgs.mpv}/bin/mpv \
          --vo=gpu-next \
          --gpu-api=vulkan \
          --hwdec=nvdec-copy \
          "$@"
      '';
    };
    # Patch the built package instead of overriding its source. An override
    # changes the derivation, so every nixpkgs bump recompiled the whole Rust
    # app. This way the stock build downloads (cache.numtide.com carries it,
    # cache.nixos.org skips it as unfree) and only server.js and the launcher
    # are made here. The stock launcher pins SERVER_PATH to its own server.js
    # with --prefix, so it can't be overridden from outside: wrap the stock
    # inner script again, with the stock wrapper's arguments and our path.
    stockStremio = stremioPkgs.stremio-linux-shell;
    stremioNativePackage = pkgs.stdenvNoCC.mkDerivation {
      pname = "stremio-linux-shell-patched";
      inherit (stockStremio) version;
      dontUnpack = true;
      nativeBuildInputs = [
        pkgs.nodejs
        pkgs.lndir
        pkgs.wrapGAppsHook4
      ];
      buildInputs = stockStremio.buildInputs;
      dontWrapGApps = true;
      installPhase = ''
        runHook preInstall
        mkdir -p $out/bin $out/libexec/stremio $out/share
        lndir -silent ${stockStremio}/share $out/share
        install -m644 ${stockStremio}/libexec/stremio/server.js $out/libexec/stremio/server.js
        node ${patchStremioServer} $out/libexec/stremio/server.js
        # Execs the stock binary; it reads the server path from SERVER_PATH.
        install -m755 ${stockStremio}/bin/.stremio-wrapped $out/bin/stremio
        runHook postInstall
      '';
      preFixup = ''
        wrapGApp $out/bin/stremio \
          --prefix XDG_DATA_DIRS : "${stockStremio}/share/gsettings-schemas/${stockStremio.name}" \
          --prefix XDG_DATA_DIRS : "${stockStremio}/share" \
          --prefix LD_LIBRARY_PATH : "${pkgs.lib.makeLibraryPath [ pkgs.addDriverRunpath.driverLink ]}" \
          --prefix PATH : "${pkgs.lib.makeBinPath [ pkgs.nodejs ]}" \
          --prefix ANV_DEBUG : "video-decode,video-encode" \
          --set SERVER_PATH "$out/libexec/stremio/server.js"
      '';
    };
    stremio = pkgs.writeShellApplication {
      name = "stremio";
      runtimeInputs = [
        pkgs.coreutils
        pkgs.procps
      ];
      text = ''
        for pid in $(pgrep -f '/share/stremio/server[.]js' || true); do
          kill "$pid" 2>/dev/null || true
          for _ in $(seq 1 20); do
            if ! kill -0 "$pid" 2>/dev/null; then
              break
            fi
            sleep 0.05
          done
        done

        export MPV_BIN="${stremioMpv}/bin/stremio-mpv"
        exec ${stremioNativePackage}/bin/stremio "$@"
      '';
    };

    stremioIcon = pkgs.runCommand "stremio-icon" { } ''
      install -Dm644 \
        ${stremioSource}/data/icons/com.stremio.Stremio.svg \
        $out/share/icons/hicolor/scalable/apps/com.stremio.Stremio.svg
    '';

  in
  {
    home.packages = [
      stremio
      stremioIcon
    ];

    xdg.desktopEntries."com.stremio.Stremio" = {
      name = "Stremio";
      comment = "Freedom To Stream";
      exec = "stremio %U";
      icon = "com.stremio.Stremio";
      categories = [
        "Utility"
        "AudioVideo"
        "Video"
        "Player"
      ];
      mimeType = [ "x-scheme-handler/stremio" ];
      startupNotify = true;
      settings = {
        Keywords = "Stremio;Media;Play;";
        StartupWMClass = "com.stremio.Stremio";
      };
    };
  };
}
