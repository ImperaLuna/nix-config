{

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

    flake-parts.url = "github:hercules-ci/flake-parts";
    import-tree.url = "github:vic/import-tree";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixvim = {
      url = "github:nix-community/nixvim";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    llm-agents.url = "github:numtide/llm-agents.nix";

    # set a dynamic SDDM lockscreen
    # check out https://github.com/Darkkal44/qylock for more information
    qylock = {
      url = "github:Darkkal44/qylock";
      flake = false;
    };

    # Patched GRUB carousel and theme, built by modules/__hosts/_systems/features/caelestia-grub.nix
    # check out https://github.com/Jvr2022/caelestia-grub for more information
    caelestia-grub = {
      url = "github:Jvr2022/caelestia-grub";
      flake = false;
    };

    # The Nova rebuild (private repo; `upgrade` passes the gh token).
    # Its UI is nova-ui (GPUI, Nova's packaging/nix/nova-ui.nix).
    #
    # Keeps its own nixpkgs pin on purpose. Nova's cache workflow
    # (.github/workflows/cache.yml) builds `nova` and `nova-ui` on each main
    # commit against that pin and pushes them to the nova-de cache. Following
    # our nixpkgs would change their hashes and miss the cache, so every
    # update would compile Nova and all its Rust dependencies here.
    # Follows the `cached` branch, which that workflow moves to each main
    # commit once it is in the cache, so an update never pins a commit whose
    # build is still running. The nova-files follow below changes neither
    # package's hash.
    nova-rebuild = {
      url = "github:ImperaLuna/Nova/cached";
      inputs.nova-files.follows = "nova-files";
    };

    # nova-bench, the Nova Files benchmark (private repo, fetched like
    # nova-rebuild). Its NixOS module lets RyzenShine drop the page cache
    # between runs without a password.
    nova-bench = {
      url = "github:ImperaLuna/nova-benchmark";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Nova Files, a GPUI file manager, installed through Nova's module.
    # Keeps its own nixpkgs pin on purpose: Nova Files' release-build CI
    # pushes `.#default` to the nova-de cache built against that pin. Making
    # it follow our nixpkgs changed its hash, so every nixpkgs update
    # compiled GPUI and Nova Files here from scratch.
    # Follows the `cached` branch, which that CI moves to each main commit
    # once it is in the cache, so an update never pins a commit whose build
    # is still running and this PC never compiles Nova Files itself.
    nova-files = {
      url = "github:ImperaLuna/Nova-Files/cached";
    };

    # Stremio held at stremio-linux-shell 1.3.0. nixpkgs 1.3.1 (2026-12-17)
    # moved server.js out of the package into its own fetchurl, which the
    # server.js patch in modules/desktop/features/apps/stremio.nix copies
    # from libexec/stremio/. Pinned by commit, so `upgrade` never moves it.
    # Drop this and use pkgs again once that module finds server.js itself.
    nixpkgs-stremio.url = "github:NixOS/nixpkgs/082643466abda56ec087bdb1279e1e1777d9c5ca";

    # Browser package consumed by modules/desktop/features/zen.
    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

  };

  outputs =
    inputs@{ flake-parts, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } (
      { ... }: {
        imports = [
          ./modules/__hosts/default.nix
          ./modules/parts.nix
          ./modules/home-stack.nix
          ./modules/_experimental/default.nix
          ./modules/__hosts/_systems/default.nix
          ./modules/terminal/default.nix
          ./modules/dev/default.nix
          ./modules/gaming/default.nix
          ./modules/desktop/default.nix
        ];
      }
    );
}
