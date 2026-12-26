{ config, pkgs, lib, user, inputs, ... }:


let
  # Configs are symlinked straight to the checkout (not copied to the store),
  # so edits in ~/.config/<app> land in the repo and apply without a rebuild.
  # Requires the repo to live at ~/nixfiles.
  repo = "${config.home.homeDirectory}/nixfiles";
  link = path: config.lib.file.mkOutOfStoreSymlink "${repo}/${path}";
  linkConfigs = names: lib.genAttrs names (name: { source = link "modules/${name}"; });
in
{
  imports = [ ./citrix.nix ]; # citrix-workspace, off in CI

  # nvim config from the checkout, edits apply without a rebuild
  # (home/modules/nvim.nix).
  my.nvim.liveConfig = true;

  home.username = user;
  home.stateVersion = "26.05";

  # ---------------------------------------------------------------- dotfiles
  xdg.configFile = linkConfigs [
    "hypr"
    "tmux"
    "ghostty"
    "alacritty"
    "kitty"
    "foot"
    "dunst"
    "mako"
    "btop"
    "lazygit"
    "mpv"
    "qt6ct"
    "quickshell"
  ] // {
    "gtk-3.0/settings.ini".source = link "modules/gtk-3.0/settings.ini";
    "gtk-4.0/settings.ini".source = link "modules/gtk-4.0/settings.ini";
    # Only read by the "Hyprland (uwsm-managed)" session; hyprland.lua checks it.
    "uwsm/env".text = ''
      export HYPR_UWSM=1
    '';
  };

  home.file = {
    ".local/scripts".source = link "modules/scripts/local";
    "bin".source = link "modules/scripts/bin";
    "Pictures/Wallpapers".source = link "wallpapers";
    # Icon font used by waybar and quickshell.
    ".local/share/fonts/Feather.ttf".source = ../../modules/fonts/Feather.ttf;
  };

  # ---------------------------------------------------------------- shell
  programs.zsh = {
    shellAliases = {
      updates = "nix flake update --flake ${repo} --output-lock-file /tmp/flake.lock.new && diff <(jq -S .nodes ${repo}/flake.lock) <(jq -S .nodes /tmp/flake.lock.new)";
      tmux-save = "~/bin/tmux-script.sh save";
      tmux-restore = "~/bin/tmux-script.sh restore";
      killtree = "~/bin/killtree.sh";
      hyprswitch = "~/bin/hyprswitch.sh";
      ollama-pull = "~/bin/ollama_pull.sh";
      tmux-session = "~/.local/scripts/tmux-sessions.sh";
    };
    initContent = ''
      ssh-add -l &>/dev/null || pass-cli ssh-agent load --vault-name "Personal" 2>/dev/null

      # Was `paru -Rcs`: remove packages added with `nix profile add` and
      # drop what nothing uses anymore. Packages from this repo are removed
      # by deleting them from the config and running `rebuild`.
      yeet() {
        nix profile remove "$@" && nix-collect-garbage
      }

      # Apply the config. In EAC Gaming, switching to the normal desktop would
      # break Proton games (see noSwitchFromEac in desktop.nix), so there it
      # only sets the next boot.
      rebuild() {
        if [[ $(uname -r) == *-cachyos-eac ]]; then
          echo "Booted into EAC Gaming: applying at the next boot instead."
          sudo nixos-rebuild boot --flake ${repo}#desktop "$@"
        else
          sudo nixos-rebuild switch --flake ${repo}#desktop "$@"
        fi
      }
      # CI (.github/workflows/kernel.yml) updates flake.lock once everything is
      # built and in Cachix, so upgrading is just pulling its lock.
      upgrade() {
        git -C ${repo} pull --rebase --autostash && rebuild "$@"
      }
    '';
  };

  home.sessionVariables = {
    BROWSER = "google-chrome-stable";
    GTK_THEME = "Adwaita:dark";
    ELECTRON_OZONE_PLATFORM_HINT = "wayland";
    ELECTRON_FORCE_IS_NATIVE_DARK_MODE = "1";
    SSH_AUTH_SOCK = "$XDG_RUNTIME_DIR/ssh-agent.socket";
    PROTON_PASS_KEY_PROVIDER = "fs";
    CUDA_CACHE_PATH = "${config.xdg.cacheHome}/nv";
    _JAVA_OPTIONS = "-Djava.util.prefs.userRoot=${config.xdg.configHome}/java";
    ANDROID_HOME = "${config.xdg.dataHome}/android";
  };


  # ---------------------------------------------------------------- theming
  # xdg-desktop-portal-gtk reads color-scheme from here and tells apps (Chrome,
  # Electron, libadwaita) to go dark.
  # (Replaces modules/scripts/local/theming.sh, which fought these settings.)
  dconf.settings."org/gnome/desktop/interface" = {
    color-scheme = "prefer-dark";
    gtk-theme = "adw-gtk3-dark";
    icon-theme = "Papirus-Dark";
    cursor-theme = config.home.pointerCursor.name;
    cursor-size = config.home.pointerCursor.size;
    font-antialiasing = "rgba";
    font-rgba-order = "bgr";
    font-hinting = "slight";
  };

  home.pointerCursor = {
    enable = true;
    package = pkgs.simp1e-cursors;
    name = "Simp1e";
    size = 24;
  };

  # ---------------------------------------------------------------- user services
  services.hyprpolkitagent.enable = true;

  # Night light. Schedule is in modules/hypr/hyprsunset.conf: ~/.config/hypr is
  # linked to the repo, so home-manager can't write the file there itself.
  services.hyprsunset.enable = true;

  # Started by Hyprland at login (see AUTOSTART in hyprland.lua). lemurs doesn't
  # start graphical-session.target, and without it dunst and the polkit agent
  # never run.
  systemd.user.targets.hyprland-session.Unit = {
    Description = "Hyprland session";
    BindsTo = [ "graphical-session.target" ];
    Wants = [ "graphical-session-pre.target" ];
    After = [ "graphical-session-pre.target" ];
  };

  systemd.user.services.dunst = {
    Unit = {
      Description = "Dunst notification daemon";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Service = {
      Type = "dbus";
      BusName = "org.freedesktop.Notifications";
      ExecStart = "${pkgs.dunst}/bin/dunst";
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };


  # ---------------------------------------------------------------- packages
  home.packages = with pkgs; [
    # --- hyprland session
    quickshell
    rofimoji
    dunst
    libnotify
    mako
    swaybg
    swayidle
    psmisc # killall, pstree, fuser
    hypridle
    hyprlock
    hyprpicker
    grimblast
    grim
    slurp
    cliphist
    wl-clipboard
    pamixer
    playerctl
    libcanberra-gtk3 # canberra-gtk-play in volume/screenshot scripts
    sound-theme-freedesktop
    brightnessctl
    kanshi
    nwg-displays
    nwg-dock-hyprland
    wdisplays
    waypipe
    xwayland-satellite
    xrandr
    wlr-randr
    networkmanagerapplet
    pavucontrol
    qt6Packages.qt6ct
    lxappearance
    papirus-icon-theme
    tokyonight-gtk-theme
    adw-gtk3
    capitaine-cursors
    yad

    # --- terminals & editors
    ghostty
    alacritty
    kitty
    foot
    wezterm
    zed-editor
    t3code # web GUI for coding agents (claude-code, codex)
    gedit
    meld
    diffuse

    # --- neovim tooling (vim.pack builds/LSPs)
    gcc
    gnumake
    cmake
    nodejs
    tree-sitter
    lua-language-server
    clang-tools
    gopls
    # rustup ships a rust-analyzer proxy too; prefer this standalone one.
    (lib.hiPrio rust-analyzer)
    typescript-language-server
    jdt-language-server
    (python3.withPackages (ps: with ps; [
      pip
      python-lsp-server
      python-lsp-ruff
      pylsp-rope
      black
      pytest
      rich
      requests
      flask
      django
      pygame
      textual
      websockets
      boto3
      pandas
      jupyter
    ]))

    # --- cli
    tmux
    tmuxp
    lazygit
    lazydocker
    fastfetch
    gh
    kubectl
    glab
    git-crypt
    mc
    eza
    erdtree
    duf
    bottom
    nvtopPackages.nvidia
    s-tui
    powertop
    fastfetch
    macchina
    onefetch
    cava
    cmatrix
    cowsay
    trash-cli
    pv
    bc
    w3m
    weechat
    yt-dlp
    ffmpeg
    imagemagick
    p7zip
    unrar
    innoextract
    sshfs
    sshpass
    rsync
    age
    agenix-cli
    whois
    traceroute
    dig
    iperf3
    ethtool
    nmap
    arp-scan
    pciutils
    lm_sensors
    android-tools
    spotifyd
    claude-code

    # --- dev
    powershell # pwsh
    go
    zig
    rustup
    gdb
    gef
    strace
    ltrace
    meson
    ninja
    pkg-config
    gradle
    maven
    jdk17
    dotnet-sdk_8
    pypy3
    ruff
    mypy
    eslint
    dart-sass
    typst
    mermaid-cli
    mdbook
    mdbook-mermaid
    ansible
    ansible-lint
    iverilog
    gtkwave
    hexedit
    dbeaver-bin
    visualvm
    jetbrains.idea # unified IntelliJ; free tier replaces Community
    ghidra-bin
    qemu

    # --- security / ctf
    binwalk
    bettercap
    aircrack-ng
    hashcat
    hcxtools
    john
    ettercap
    fcrackzip
    ropgadget

    # --- browsers / communication
    firefox
    librewolf
    chromium
    google-chrome
    inputs.helium.packages.${pkgs.stdenv.hostPlatform.system}.helium
    signal-desktop
    vesktop
    zoom-us
    protonmail-bridge
    proton-vpn
    proton-pass
    proton-pass-cli # pass-cli (ssh-agent in zsh + hypr)
    bitwarden-desktop

    # --- media
    mpv
    vlc
    imv
    feh
    spotify
    pear-desktop # youtube-music
    cantata
    obs-studio
    handbrake
    delfin
    qbittorrent
    filezilla

    # --- graphics / office / cad
    gimp
    pinta
    kdePackages.kolourpaint
    blender
    freecad
    kicad
    openscad
    libreoffice
    calibre
    zathura
    sioyek
    kdePackages.okular

    # --- files
    kdePackages.dolphin
    kdePackages.ark
    kdePackages.gwenview
    file-roller
    gnome-disk-utility
    kdiskmark
    rpi-imager

    # --- gaming
    lutris
    heroic
    epic-games-launcher
    prismlauncher
    protontricks
    protonup-qt
    wineWow64Packages.staging
    winetricks
    mangohud
    retroarch
    ppsspp
    pcsx2
    rpcs3
    shadps4
    eden
    chiaki-ng
    dosbox
    parsec-bin
    bottles
    looking-glass-client

    # --- misc
    cameractrls
    unityhub
    geekbench
    android-backup-extractor
    webcord
    tinymediamanager
  ];
}
