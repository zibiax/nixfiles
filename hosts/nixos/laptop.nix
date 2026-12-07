{ lib, pkgs, ... }:

{
  networking.hostName = "nix-laptop";

  services.pipewire = {
    enable = true;
    alsa.enable = true;
    pulse.enable = true;
    jack.enable = true;
  };

  hardware.bluetooth.enable = true;
  services.fwupd.enable = true;

  services.tlp = {
    enable = true;
    settings = {
      TLP_DEFAULT_MODE = "BAT";
      TLP_PERSISTENT_DEFAULT = 1;
    };
  };

  powerManagement.cpuFreqGovernor = lib.mkDefault "schedutil";
  services.logind.settings.Login = {
    HandleLidSwitchExternalPower = "suspend";
    HandleLidSwitchDocked = "ignore";
  };

  environment.systemPackages = with pkgs; [
    acpi
    powertop
  ];

  # Home Manager's Hyprland module sets up xdg-desktop-portal for the user;
  # with useUserPackages its portal and .desktop files must be linked here.
  environment.pathsToLink = [ "/share/applications" "/share/xdg-desktop-portal" ];
}
