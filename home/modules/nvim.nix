# Neovim with this repo's config (modules/nvim), on every profile.
# Plugins come from nixpkgs (modules/nvim/nix/neovim.nix); vim.pack installs
# only the few that aren't packaged, and writes its lockfile to
# ~/.config/nvim.
{ config, pkgs, lib, ... }:

let
  cfg = config.my.nvim;
  repo = "${config.home.homeDirectory}/nixfiles";
in
{
  options.my.nvim.liveConfig = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = ''
      Load the config straight from the ~/nixfiles checkout, so edits apply
      without a rebuild. Off by default: machines without the checkout get
      a copy of modules/nvim in the Nix store instead.
    '';
  };

  config = {
    home.packages = [
      (pkgs.callPackage ../../modules/nvim/nix/neovim.nix {
        configDir = if cfg.liveConfig then "${repo}/modules/nvim" else ../../modules/nvim;
      })
    ];

    xdg.configFile = lib.mkIf cfg.liveConfig {
      "nvim".source = config.lib.file.mkOutOfStoreSymlink "${repo}/modules/nvim";
    };
  };
}
