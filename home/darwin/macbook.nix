{ pkgs, ... }:

{

  home.packages = with pkgs; [
    jq
    wget
    aerospace
    ghostty-bin
    gawk
    neovim
    sketchybar
  ];

  home.file."Library/Application Support/ghostty/config" = {
    source = ../../modules/ghostty/config;
  };
}
