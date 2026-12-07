{ config, pkgs, user, ... }:

{
  networking.hostName = "nix-macbook";

  # system.defaults and homebrew apply to this user.
  system.primaryUser = user;
  # home-manager needs the user's home directory.
  users.users.${user}.home = "/Users/${user}";

  system.defaults = {
    NSGlobalDomain = {
      AppleShowAllExtensions = true;
      NSAutomaticCapitalizationEnabled = false;
    };
    dock.autohide = true;
    finder = {
      AppleShowAllFiles = true;
      FXPreferredViewStyle = "Nlsv";
    };
  };

  security.pam.services.sudo_local.touchIdAuth = true;
  system.activationScripts.postActivation.text = ''
    /usr/bin/osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to true'
  '';

  homebrew = {
    enable = true;
    onActivation = {
      autoUpdate = true;
      cleanup = "zap";
    };
    brews = [ "mas" ];
    casks = [
      "rectangle"
      "raycast"
      "helium-browser" # the helium flake only packages Linux
      "epic-games" # Epic Games Launcher
    ];
  };

  environment.systemPackages = with pkgs; [
    mas
  ];
}
