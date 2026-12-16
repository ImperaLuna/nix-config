{ pkgs, ... }:

{
  imports = [
    ./_keymaps.nix
    ./_inline-usages.nix
    ./_lsp.nix
    ./_opts.nix
    ./_plugins.nix
    ./_theme.nix
  ];

  programs.nixvim = {
    enable = true;
    package = pkgs.neovim-unwrapped;
    # The flake makes nixvim follow our nixpkgs, so its neovim wrapper
    # matches pkgs.neovim-unwrapped. Say so here to silence nixvim's warning
    # about the follows changing this default.
    nixpkgs.source = pkgs.path;
    viAlias = true;
    vimAlias = true;
    withPython3 = true;
    withRuby = false;
  };
}
