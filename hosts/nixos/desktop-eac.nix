{ inputs, lib, ... }:

# The desktop booted on the CachyOS-signed kernel, for games that use Easy
# Anti-Cheat Linux v2 (Fortnite). Everything else comes from desktop.nix.
#
# EAC accepts the system only with Secure Boot on, every kernel module signed
# by CachyOS, and kernel lockdown. So this configuration:
#   - uses CachyOS's signed kernel and signed nvidia-open modules
#     (with the matching 620.85.02 userspace driver),
#   - boots through CachyOS's signed systemd-boot in \EFI\eac-nix on the ESP,
#   - can't load modules we build ourselves, so it drops VirtualBox and the
#     OBS virtual camera (v4l2loopback). Docker, Steam, Waydroid etc. stay.
#
# It is never switched to directly. The normal desktop builds it and copies
# it to the ESP after every switch (eac-nix-update.service, set up in
# desktop.nix). Boot it with `eac-boot` (defined in desktop.nix): EAC only
# accepts a boot through CachyOS's loader, not the Lanzaboote menu entry.
# Firmware setup (Secure Boot, CachyOS CA): see the eac-nix DEPLOYMENT.md.
{
  imports = [ inputs.eac-nix.nixosModules.default ];

  programs.eac-nix = {
    enable = true;
    nvidia.enable = true;
    update.enable = lib.mkForce false; # the normal desktop deploys this one
  };
  nixpkgs.config.nvidia.acceptLicense = true;

  # desktop.nix blocks switching to the normal desktop from EAC Gaming; this
  # system is the one that matches the EAC boot, so allow it here.
  system.preSwitchChecks.noSwitchFromEac = lib.mkForce "";

  # This system boots through CachyOS's own signed loader, not Lanzaboote.
  boot.lanzaboote.enable = lib.mkForce false;

  # Unsigned out-of-tree modules: the signed kernel refuses to load them.
  virtualisation.virtualbox.host.enable = lib.mkForce false;
  programs.obs-studio.enableVirtualCamera = lib.mkForce false;
}
