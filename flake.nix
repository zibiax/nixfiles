{
  description = "Unified NixOS, macOS, and server configuration";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    nix-darwin = {
      url = "github:LnL7/nix-darwin";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixos-hardware.url = "github:NixOS/nixos-hardware";
    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    flake-utils.url = "github:numtide/flake-utils";
    # CachyOS kernels. `release` tracks versions known to build; don't make it
    # follow our nixpkgs, the patches are pinned against its own.
    nix-cachyos-kernel.url = "github:xddxdd/nix-cachyos-kernel/release";
    # Secure Boot for the normal desktop: signs systemd-boot and the kernels
    # with our own keys (/var/lib/sbctl). Pinned to a release tag.
    lanzaboote = {
      url = "github:nix-community/lanzaboote/v1.2.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # CachyOS-signed kernel, NVIDIA modules and boot loader for Easy
    # Anti-Cheat (Fortnite); used only by the desktop-eac configuration.
    eac-nix = {
      url = "github:d1shburn/eac-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    helium = {
      url = "path:./flakes/helium";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = inputs@{ self, nixpkgs, nix-darwin, home-manager, nixos-hardware, agenix, flake-utils, ... }:
    let
      defaultUser = "lakrisal";
      sharedHome = [ ./home/modules/common.nix ];
      linuxHomeShared = sharedHome ++ [ ./home/linux/common.nix ];
      serverHomeShared = sharedHome ++ [ ./home/server/common.nix ];
      darwinHomeShared = sharedHome ++ [ ./home/darwin/common.nix ];
      mkHomeConfig = user: shared: modulePath: {
        home-manager.useGlobalPkgs = true;
        home-manager.useUserPackages = true;
        home-manager.backupFileExtension = "hm-bak";
        home-manager.extraSpecialArgs = { inherit inputs user; };
        home-manager.sharedModules = shared;
        home-manager.users.${user} = import modulePath;
      };
      mkNixos = { system ? "x86_64-linux", user ? defaultUser, homeShared, homeModule, modules }:
        nixpkgs.lib.nixosSystem {
          inherit system;
          specialArgs = { inherit inputs user; };
          modules = [
            ./hosts/nixos/common.nix
            inputs.agenix.nixosModules.default
            ./modules/secrets/linux-ssh-key.nix
            home-manager.nixosModules.home-manager
            (mkHomeConfig user homeShared homeModule)
          ] ++ modules;
        };
    in
    {
      nixosConfigurations = {
        # Main desktop (MSI B450 / Ryzen 7 5700X / RTX 2060), replaces the EndeavourOS install.
        desktop = mkNixos {
          user = "martin";
          homeShared = linuxHomeShared;
          homeModule = ./home/linux/desktop.nix;
          modules = [ ./hosts/nixos/desktop.nix ];
        };

        # The same desktop on the CachyOS-signed kernel, for games that need
        # Easy Anti-Cheat. Not switched to directly: the desktop deploys it to
        # its own boot entry (see hosts/nixos/desktop-eac.nix).
        desktop-eac = mkNixos {
          user = "martin";
          homeShared = linuxHomeShared;
          homeModule = ./home/linux/desktop.nix;
          modules = [
            ./hosts/nixos/desktop.nix
            ./hosts/nixos/desktop-eac.nix
          ];
        };

        laptop = mkNixos {
          homeShared = linuxHomeShared;
          homeModule = ./home/linux/laptop.nix;
          modules = [ ./hosts/nixos/laptop.nix ];
        };

        headless-x86 = mkNixos {
          homeShared = serverHomeShared;
          homeModule = ./home/server/headless.nix;
          modules = [
            ./hosts/nixos/server/common.nix
            ./hosts/nixos/server/headless-x86.nix
          ];
        };

        raspberry-pi = mkNixos {
          system = "aarch64-linux";
          homeShared = serverHomeShared;
          homeModule = ./home/server/headless.nix;
          modules = [
            ./hosts/nixos/server/common.nix
            ./hosts/nixos/server/raspberry-pi.nix
          ];
        };
      };

      # What CI builds (.github/workflows/kernel.yml): the real system minus
      # packages CI can't fetch, e.g. Citrix's non-redistributable tarball.
      ciSystems.desktop =
        (self.nixosConfigurations.desktop.extendModules {
          modules = [ { home-manager.users.martin.my.citrix.enable = false; } ];
        }).config.system.build.toplevel;

      darwinConfigurations = {
        macbook = nix-darwin.lib.darwinSystem {
          system = "aarch64-darwin";
          specialArgs = { inherit inputs; user = defaultUser; };
          modules = [
            inputs.agenix.darwinModules.default
            ./hosts/darwin/common.nix
            ./hosts/darwin/macbook.nix
            home-manager.darwinModules.home-manager
            (mkHomeConfig defaultUser darwinHomeShared ./home/darwin/macbook.nix)
          ];
        };
      };

    }
    // flake-utils.lib.eachDefaultSystem (system: {
      packages.agenix = inputs.agenix.packages.${system}.default;
      formatter = nixpkgs.legacyPackages.${system}.alejandra;
    });
}
