{ config, lib, pkgs, user, inputs, ... }:

let
  # `eac-boot`: restart straight into EAC Gaming. EAC only accepts a boot that
  # goes through CachyOS's signed loader (\EFI\eac-nix), so this sets that
  # firmware entry as BootNext and tells the loader (via LoaderEntryOneShot)
  # to start "EAC Gaming" without waiting in its menu. Picking "EAC Gaming" in
  # the normal NixOS menu instead boots the same system, but EAC rejects it.
  # Works from both the normal and the EAC system; affects only the next boot.
  eacBoot = pkgs.writeShellApplication {
    name = "eac-boot";
    runtimeInputs = with pkgs; [ efibootmgr util-linux systemd ];
    text = ''
      if (( EUID != 0 )); then exec sudo "$0" "$@"; fi
      test -s /boot/loader/entries/eac-nix-gaming.conf ||
        { echo "EAC Gaming isn't deployed yet: journalctl -u eac-nix-update" >&2; exit 1; }
      partuuid=$(lsblk -dnro PARTUUID "$(findmnt -rn -o SOURCE --mountpoint /boot)")
      entry=$(efibootmgr | grep -i ",gpt,$partuuid," |
        grep -i '\\efi\\eac-nix\\systemd-bootx64.efi' |
        sed -nE 's/^Boot([[:xdigit:]]{4})\*.*/\1/p')
      if [[ -z $entry || $entry == *$'\n'* ]]; then
        echo "Expected one 'NixOS EAC Gaming' firmware entry; re-create it with:" >&2
        printf '%s\n' "  sudo efibootmgr --create-only --disk /dev/nvme0n1 --part 1 --label 'NixOS EAC Gaming' --loader '\EFI\eac-nix\systemd-bootx64.efi'" >&2
        exit 1
      fi
      efibootmgr -q --bootnext "$entry"
      bootctl set-oneshot eac-nix-gaming.conf
      echo "Restarting into EAC Gaming..."
      systemctl reboot
    '';
  };
in
{
  imports = [
    ./hardware/desktop.nix
    # CachyOS kernel from CI, plus the caches that serve it.
    ./cachyos-kernel.nix
    inputs.lanzaboote.nixosModules.lanzaboote
    inputs.eac-nix.nixosModules.update
  ];

  networking.hostName = "martin-linux";
  # Pi-hole on the Raspberry Pi for every connection, instead of what the
  # router hands out (it can't be set to hand out Pi-hole). glibc asks the
  # servers in order, so Cloudflare is only used when the Pi doesn't answer.
  networking.networkmanager.settings."global-dns-domain-*".servers = "192.168.0.60,1.1.1.1";

  # ---------------------------------------------------------------- boot
  # Secure Boot via Lanzaboote: it installs systemd-boot itself and signs it
  # and every generation's kernel with our keys in /var/lib/sbctl, so the
  # plain systemd-boot module is off. The keys must exist before the first
  # switch (`sudo sbctl create-keys`), and be enrolled in the firmware
  # together with Microsoft's (the RTX 2060's firmware is signed by them) and
  # the CachyOS EAC CA (for desktop-eac).
  boot.loader.systemd-boot.enable = lib.mkForce false;
  boot.lanzaboote = {
    enable = true;
    pkiBundle = "/var/lib/sbctl";
    configurationLimit = 10;
  };
  boot.loader.efi.canTouchEfiVariables = true;

  # After every switch (and boot), build the desktop-eac configuration and
  # copy it to its own "EAC Gaming" boot entry; see desktop-eac.nix.
  # Log: journalctl -u eac-nix-update
  programs.eac-nix.update = {
    enable = true;
    flake = inputs.self.outPath;
    configuration = "desktop-eac";
  };

  # Refuse to activate this (normal) system while booted into EAC Gaming. It
  # would put its NVIDIA userspace under EAC's kernel module, and every Proton
  # game then hangs at "Processing install script" (explorer.exe crash loop).
  # `boot` stays allowed: it only changes the next boot. desktop-eac.nix
  # turns this off, so `nixos-rebuild test .#desktop-eac` still works there.
  system.preSwitchChecks.noSwitchFromEac = ''
    case "$(${pkgs.coreutils}/bin/uname -r)" in
      *-cachyos-eac)
        case "$2" in
          boot|dry-activate) ;;
          *)
            echo "Booted into EAC Gaming: '$2' to the normal desktop would break Proton games." >&2
            echo "  Next boot:  sudo nixos-rebuild boot --flake ~/nixfiles#desktop" >&2
            echo "  Right now:  sudo nixos-rebuild test --flake ~/nixfiles#desktop-eac" >&2
            exit 1 ;;
        esac ;;
    esac
  '';

  boot.supportedFilesystems = [ "ntfs" ];

  zramSwap.enable = true;
  # The CachyOS kernel turns zswap on by default, which sits in front of zram
  # and compresses every swapped page twice.
  boot.kernelParams = [ "zswap.enabled=0" ];

  console.keyMap = "sv-latin1";
  services.xserver.xkb.layout = "se";

  # ---------------------------------------------------------------- data drives
  # Separate disks, so these UUIDs survive reformatting the NVMe.
  # nofail: don't drop to emergency mode if a drive is missing.
  fileSystems."/home/${user}/media/Vault" = {
    device = "/dev/disk/by-uuid/3EF0AF82F0AF3F51";
    fsType = "ntfs-3g";
    options = [ "permissions" "nofail" "x-gvfs-show" "x-gvfs-name=Vault" ];
  };
  fileSystems."/home/${user}/media/Backup" = {
    device = "/dev/disk/by-uuid/1636de45-33d3-4856-9bc6-14e16d0eebe9";
    fsType = "ext4";
    options = [ "nofail" "x-gvfs-name=Backup" ];
  };
  fileSystems."/home/${user}/media/Big" = {
    device = "/dev/disk/by-uuid/10961E31961E17B4";
    fsType = "ntfs-3g";
    options = [ "permissions" "nofail" "x-gvfs-show" "x-gvfs-name=Big" ];
  };

  # ---------------------------------------------------------------- nvidia (RTX 2060, Turing)
  hardware.graphics = {
    enable = true;
    enable32Bit = true;
    extraPackages = with pkgs; [ nvidia-vaapi-driver ];
  };
  services.xserver.videoDrivers = [ "nvidia" ];
  hardware.nvidia = {
    # Closed module with GSP firmware off: on the open module (which always
    # runs GSP) this Turing card hung twice in GSP/PMU paths (Xid 109 on
    # 2026-12-13, Xid 62 + 154 "PMU halted" on 2026-12-17, idle both times).
    # desktop-eac is unaffected: eac-nix forces CachyOS's signed open modules.
    open = false;
    modesetting.enable = true;
    nvidiaSettings = true;
    powerManagement.enable = true; # keeps VRAM across suspend
    package = config.boot.kernelPackages.nvidiaPackages.stable;
  };
  # GPU tuning (undervolt via clock offset + max clock lock); the daemon
  # reapplies the settings saved in the GUI at boot.
  services.lact.enable = true;

  # ---------------------------------------------------------------- user
  users.users.${user} = {
    description = "Martin";
    # Samba guests need to traverse ~ to reach ~/media (NixOS defaults to 700).
    homeMode = "755";
    extraGroups = [ "docker" "vboxusers" "libvirtd" "wireshark" "rfkill" "input" "dialout" "seat" ];
    # Proton Pass key "Martin-ssh" (SHA256:1djDWVtU53ho5+yn3nbVdRP2/cXsidrho67XxyruVEE)
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMNDaGaVQO2NPpveAyT22N/2buyaREkMTf4TXS8VOdqy martin@evenbom.se"
    ];
  };

  # ---------------------------------------------------------------- desktop
  # Log in with lemurs; it lists the Hyprland session from programs.hyprland.
  programs.hyprland = {
    enable = true;
    # Adds a second "Hyprland (uwsm-managed)" session in lemurs, next to the
    # plain one. Testing it; see hyprland.lua for how the two differ.
    withUWSM = true;
  };
  services.displayManager.lemurs.enable = true;
  xdg.portal = {
    enable = true;
    extraPortals = with pkgs; [ xdg-desktop-portal-gtk ];
  };
  programs.dconf.enable = true; # dconf.settings in home/linux/desktop.nix
  security.polkit.enable = true;
  security.pam.services.hyprlock = { };
  services.gnome.gnome-keyring.enable = true;
  # gnome-keyring turns on gcr's ssh-agent, which takes over SSH_AUTH_SOCK.
  # Keys come from Proton Pass into the plain ssh-agent started by Hyprland.
  services.gnome.gcr-ssh-agent.enable = false;
  services.gvfs.enable = true;
  services.tumbler.enable = true;
  services.udisks2.enable = true;
  services.upower.enable = true;
  services.power-profiles-daemon.enable = true;
  programs.thunar = {
    enable = true;
    plugins = with pkgs; [ thunar-archive-plugin thunar-media-tags-plugin thunar-volman ];
  };

  # ---------------------------------------------------------------- audio / bluetooth / printing
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    jack.enable = true;
    # WirePlumber only starts Bluetooth audio for a session on an active seat,
    # and lemurs sessions have no seat, so A2DP never registered.
    wireplumber.extraConfig."10-bluez-no-seat" = {
      "wireplumber.profiles".main."monitor.bluez.seat-monitoring" = "disabled";
    };
  };
  hardware.bluetooth.enable = true;
  # The Realtek dongle (0bda:a760, RTL8761B) times out on HCI commands and
  # resets in a loop when USB autosuspend is on.
  boot.extraModprobeConfig = lib.mkMerge [
    ''
      options btusb enable_autosuspend=n
    ''
    # GSP off (see hardware.nvidia above). Only with the closed module: the
    # open one, which desktop-eac uses, can't run without GSP.
    (lib.mkIf (!config.hardware.nvidia.open) ''
      options nvidia NVreg_EnableGpuFirmware=0
    '')
  ];
  services.blueman.enable = true;
  services.printing.enable = true;
  services.avahi = {
    enable = true;
    nssmdns4 = true;
    openFirewall = true;
  };

  # ---------------------------------------------------------------- gaming
  programs.steam = {
    enable = true;
    remotePlay.openFirewall = true;
    gamescopeSession.enable = true;
    extraCompatPackages = with pkgs; [ proton-ge-bin ];
    # Launch-option wrappers run inside Steam's FHS sandbox, which can't see
    # /etc/profiles; ~/bin/sekiro-launch starts a tool with protontricks-launch.
    extraPackages = with pkgs; [ protontricks ];
  };
  programs.gamemode.enable = true;
  programs.gamescope.enable = true;
  # G502 SE HERO: DPI, buttons and LEDs via Piper (talks to ratbagd over D-Bus).
  services.ratbagd.enable = true;

  # chiaki-ng discovery broadcasts to the LAN, and the PlayStation answers
  # from 9302 (PS5) / 987 (PS4) to a random port. A reply to a broadcast
  # isn't matched by conntrack, so accept it explicitly.
  networking.firewall.extraCommands = ''
    iptables -I nixos-fw -s 192.168.0.0/24 -p udp -m multiport --sports 987,9302 -j nixos-fw-accept
  '';

  # ---------------------------------------------------------------- virtualisation
  virtualisation.docker.enable = true;
  hardware.nvidia-container-toolkit.enable = true;
  virtualisation.virtualbox.host.enable = true;
  # QEMU/KVM with virt-manager: kvm_amd ships with the kernel, so unlike
  # VirtualBox this also works on desktop-eac's signed kernel.
  virtualisation.libvirtd.enable = true;
  programs.virt-manager.enable = true;
  virtualisation.waydroid.enable = true;

  # Docker sets the FORWARD policy to DROP, which cuts Waydroid off from the
  # network (was /etc/systemd/system/waydroid-docker-fix.service on Arch).
  systemd.services.waydroid-docker-fix = {
    description = "Allow Waydroid traffic through Docker's FORWARD chain";
    after = [ "docker.service" "waydroid-container.service" ];
    requires = [ "docker.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = [
        "${pkgs.iptables}/bin/iptables -I DOCKER-USER -i waydroid0 -j ACCEPT"
        "${pkgs.iptables}/bin/iptables -I DOCKER-USER -o waydroid0 -j ACCEPT"
      ];
    };
  };

  # USB access without root (were /etc/udev/rules.d/{51-android,99-gd32v}.rules).
  # Arch used GROUP="plugdev", which NixOS doesn't have; uaccess grants the
  # logged-in user instead.
  services.udev.extraRules = ''
    SUBSYSTEM=="usb", ATTR{idVendor}=="2a70", MODE="0666", TAG+="uaccess"
    ATTRS{idVendor}=="28e9", ATTRS{idProduct}=="0189", MODE="0666", ENV{ID_MM_DEVICE_IGNORE}="1", ENV{ID_MM_PORT_IGNORE}="1"

    # PlayStation controllers (DualShock 4, DualSense, DualSense Edge): Steam
    # Input reads them through hidraw. Steam's udev rules grant that only via
    # uaccess, which needs a session on a seat, and lemurs sessions have none
    # (see the WirePlumber note above). Give the input group access instead.
    # KERNELS matches both USB (0003:) and Bluetooth (0005:) devices.
    KERNEL=="hidraw*", KERNELS=="*054C:05C4*|*054C:09CC*|*054C:0CE6*|*054C:0DF2*", MODE="0660", GROUP="input"
    # Same problem for uinput: Steam Input creates the virtual Xbox controller
    # games see through it, so without access the overlay works but games
    # get no controller.
    KERNEL=="uinput", SUBSYSTEM=="misc", MODE="0660", GROUP="input"
  '';

  # ---------------------------------------------------------------- servers
  services.openssh.enable = true;
  programs.ssh.knownHosts."github.com".publicKey =
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl";

  # Share ~/media. Set the samba password once with: sudo smbpasswd -a ${user}
  services.samba = {
    enable = true;
    openFirewall = true;
    settings = {
      global = {
        "server min protocol" = "SMB3_00";
        workgroup = "WORKGROUP";
        security = "user";
      };
      ${user} = {
        comment = "Martin-server";
        path = "/home/${user}/media";
        browseable = "yes";
        "read only" = "no";
        "create mask" = "0775";
        "directory mask" = "0775";
        public = "yes";
        writeable = "yes";
      };
    };
  };

  services.mysql = {
    enable = true;
    package = pkgs.mariadb;
  };

  # ---------------------------------------------------------------- misc programs
  programs.wireshark = {
    enable = true;
    package = pkgs.wireshark;
  };
  programs.obs-studio = {
    enable = true;
    enableVirtualCamera = true; # v4l2loopback
  };
  # Run unpatched binaries (mason LSPs, AppImages, downloaded tools).
  programs.nix-ld.enable = true;
  programs.appimage = {
    enable = true;
    binfmt = true;
    # Libs AppImages expect from the host but don't bundle (e.g. lichii).
    package = pkgs.appimage-run.override {
      extraPkgs = pkgs: with pkgs; [
        libgpg-error
        libgcrypt
      ];
    };
  };
  services.flatpak.enable = true; # Bottles was a flatpak on Arch
  services.fwupd.enable = true;
  services.fstrim.enable = true;

  fonts.packages = with pkgs; [
    noto-fonts
    noto-fonts-cjk-sans
    noto-fonts-color-emoji
    source-han-sans
    jetbrains-mono
    nerd-fonts.jetbrains-mono
    nerd-fonts.go-mono
    nerd-fonts.space-mono
    nerd-fonts.symbols-only
    font-awesome
    liberation_ttf
    dejavu_fonts
    ubuntu-classic
    open-sans
    cantarell-fonts
  ];

  environment.systemPackages = with pkgs; [
    curl
    git
    wget
    ntfs3g
    exfatprogs
    pciutils
    usbutils
    lshw
    smartmontools
    efibootmgr
    sbctl # Secure Boot keys; `sudo sbctl verify` checks what Lanzaboote signed
    eacBoot # `eac-boot`: restart into EAC Gaming (see the top of this file)
    socat
    piper
  ];

  system.stateVersion = lib.mkForce "26.05";
}
