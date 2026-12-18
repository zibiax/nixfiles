{ lib, pkgs, user, ... }:

{
  imports = [
    ../hardware/headless-x86.nix
    # Same CachyOS kernel as the desktop, prebuilt by CI in Cachix.
    ../cachyos-kernel.nix
  ];

  networking.hostName = "nix-headless";

  # Auto-upgrade (server/common.nix) pulls this config from GitHub.
  system.autoUpgrade.flake = "github:zibiax/nixfiles#headless-x86";

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi = {
    canTouchEfiVariables = true;
    efiSysMountPoint = "/boot";
  };

  services.qemuGuest.enable = lib.mkDefault true;
  virtualisation.docker.enable = true;
  users.groups.docker.members = [ user ];

  environment.systemPackages = with pkgs; [
    gitMinimal
    lm_sensors
  ];

  networking.firewall.allowedTCPPorts = [ 22 80 443 ];
}
