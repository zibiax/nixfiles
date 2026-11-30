{ pkgs, ... }:

{
  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    settings."*" = {
      ForwardX11 = false;
      ServerAliveInterval = 60;
    };
  };

  home.packages = with pkgs; [
    rsync
    sysstat
  ];
}
