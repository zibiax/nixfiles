# CachyOS kernel, built by .github/workflows/kernel.yml and pushed to Cachix.
# Shared by every x86 host so they all use the kernel CI already built.
# x86_64-v3 needs AVX2 (Zen 3 has it, but not AVX-512, so v3 is the highest
# level the desktop runs). A VM must expose it, e.g. CPU model host-passthrough.
{ pkgs, inputs, ... }:

{
  nixpkgs.overlays = [ inputs.nix-cachyos-kernel.overlays.pinned ];
  boot.kernelPackages = pkgs.cachyosKernels.linuxPackages-cachyos-latest-lto-x86_64-v3;

  nix.settings = {
    extra-substituters = [
      "https://zibiax.cachix.org"
      # nix-cachyos-kernel author's Hydra cache: has the `release` branch
      # kernels prebuilt (see that flake's docs/binary-cache.md).
      "https://cache.lantian.pub/lantian"
    ];
    extra-trusted-public-keys = [
      # Public key from https://app.cachix.org/cache/zibiax
      "zibiax.cachix.org-1:hv/erLbzkaytiLpCDbH5pEKSG1BopOwEiu4t2PrSRyY="
      "lantian:WVGO7vsRMSEN+h7Lp7kv6SAmrkEXgUGbbXm7jMDjBuQ="
    ];
  };
}
