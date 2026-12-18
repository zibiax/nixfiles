{ lib, pkgs, inputs, modulesPath, ... }:

{
  imports = [
    inputs.nixos-hardware.nixosModules.raspberry-pi-4
    # Defines sdImage and the SD card's root filesystem (label NIXOS_SD).
    "${modulesPath}/installer/sd-card/sd-image-aarch64.nix"
  ];

  networking.hostName = "nix-pi";

  # Auto-upgrade (server/common.nix) pulls this config from GitHub.
  system.autoUpgrade.flake = "github:zibiax/nixfiles#raspberry-pi";

  boot.loader.grub.enable = false;
  boot.loader.generic-extlinux-compatible.enable = true;

  hardware.enableRedistributableFirmware = true;
  hardware.bluetooth.enable = false;

  sdImage.compressImage = false;
  # The SD image module enables ZFS support; the root isn't ZFS.
  boot.zfs.forceImportRoot = false;

  environment.systemPackages = with pkgs; [
    vim
    usbutils
  ];

  services.openssh.enable = true;

  networking.firewall.allowedTCPPorts = [ 22 80 443 ];
}
