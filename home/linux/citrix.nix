{ config, lib, pkgs, ... }:

# Citrix doesn't allow redistribution: download linuxx64-<version>.tar.gz
# from citrix.com and `nix-store --add-file` it, or the build fails. CI can't
# do that, so it builds the desktop with this turned off (ciSystems in flake.nix).
{
  options.my.citrix.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Install Citrix Workspace (needs the tarball in the local store).";
  };

  config = lib.mkIf config.my.citrix.enable {
    home.packages = [ pkgs.citrix-workspace ];
  };
}
