{ config, pkgs, lib, ... }:

{
  home.homeDirectory = lib.mkDefault "/home/${config.home.username}";

  programs.tmux = {
    enable = true;
    clock24 = true;
  };

  programs.delta = {
    enable = true;
    enableGitIntegration = true;
  };

  home.packages = with pkgs; [
    bottom
    mosh
  ];
}
