{ lib, pkgs, ... }:

{
  networking.hostName = lib.mkDefault "nix-mac";
  # Set once at install; see `darwin-rebuild changelog` before changing.
  system.stateVersion = 6;
  time.timeZone = "Europe/Stockholm";

  programs.zsh.enable = true;

  nix.settings = {
    experimental-features = [ "nix-command" "flakes" ];
    auto-optimise-store = true;
  };

  environment.systemPackages = with pkgs; [
    git
    neovim
    ripgrep
  ];
}
