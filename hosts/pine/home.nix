{
  config,
  pkgs,
  ...
}:

{
  fonts.fontconfig.enable = true;
  nixpkgs.config.allowUnfree = true;
  home = {
    packages = with pkgs; [
      ### fonts
      nerd-fonts.fira-code # Nerd Fonts: Programming ligatures, extension of Fira Mono font, enlarged operators

      # adwaita-qt # Adwaita style for Qt apps
      # adwaita-qt6 # Adwaita style for Qt6 apps
      # awscli2 # Unified tool to manage your AWS services
      # beekeeper-studio # SQL client
      # bitcoind # Bitcoin core
      # blueman # GTK-based Bluetooth Manager
      # brightnessctl # Read and control device brightness
      # clang # C language family frontend for LLVM
      claude-code # Claude Code editor
      # code-cursor # Cursor IDE
      curl # Command line tool for transferring files with URL syntax
      cursor-cli # Cursor CLI
      doggo # Replacement for dig
      duf # Disk Usage/Free Utility
      dust # du, but more intuitive (disk usage)
      # evil-helix # Helix editor with vim keybindings
      fd # Simple, fast and user-friendly alternative to find
      ffmpeg # Audio conversion
      fnm # Fast and simple Node.js version manager
      fontconfig
      # gcc # GNU compiler collection
      # gcr # GNOME crypto services (daemon and tools), required for gpg pinentry-gnome3
      gh # GitHub CLI
      # ghostty # Fast, native, feature-rich terminal emulator pushing modern features
      # heroku # Heroku CLI
      # host # Resolve domain names to ip addresses and vice versa
      git-crypt # Transparent file encryption in git
      # grim # Grab images from a Wayland compositor
      # hello # CLI hello world
      # kanata # Tool to improve keyboard comfort and usability with advanced customization
      # kdePackages.qt6ct # Qt6 Configuration Tool
      lazydocker # Simple terminal UI for both docker and docker-compose
      lazygit # Simple terminal UI for git commands
      # libsForQt5.qt5.qtwayland # Cross-platform app framework for C++
      # libsForQt5.qt5ct # Qt5 Configuration Tool
      # meson # Open source, fast and friendly build system made in Python
      mise # Front-end to your dev env
      # mongosh # MongoDB Shell
      # nautilus # File manager for GNOME
      neovim # Text editor / IDE
      nixgl.nixGLIntel # Helps some Nix packages run on non-NixOS
      # nodejs-14.nodejs-14_x # NodeJS 14
      nodejs_24
      # opencode # terminal-based open source ai agent
      # openssh # Implementation of the SSH protocol — disabled: use Fedora's /usr/bin/ssh so crypto-policies KEX algos (mlkem) parse
      # pamixer # Pulseaudio command line mixer
      pinentry-gnome3 # GnuPG’s interface to passphrase input
      # postman # API client
      procs # Modern ps
      # rustlings # Explore the Rust programming language and learn more about it while doing exercises
      sd # Intuitive find & replace CLI (sed alternative)
      # seahorse # Application for managing encryption keys and passwords in the GnomeKeyring
      # slurp # Select a region of the screen in a Wayland compositor
      somo # Socket and port monitoring tool (replacement for ss)
      # sparrow # Modern desktop Bitcoin wallet application
      speedtest-go # CLI and Go API to Test Internet Speed using speedtest.net
      # swayosd # on screen display for keyboard shortcuts such as volume and brightness
      # terraform # Tool for building, changing, and versioning infrastructure
      tldr # Simplified and community-driven man pages
      trash-cli # Command line interface to the freedesktop.org trashcan
      # waypipe # Network proxy for Wayland clients (applications)
      # wezterm # Terminal Emulator
      wl-clipboard # Wayland clipboard utilities, wl-copy and wl-paste
      xdg-utils # Tools that assist applications with a variety of desktop integration tasks
      xlsclients # Lists any applications running under Xwayland

      # Programming language tools (lang servers, formatters, etc.)
      # ccls # C/c++ language server; doesn't build against current Clang
      nil
      nixd
      nixfmt # Code formatter for nix
      prettier
      # python312Packages.python-lsp-server
      terraform-ls # Terraform Language Server (official)
    ];
    homeDirectory = "/home/${config.home.username}";
    preferXdgDirectories = true;
    sessionPath = [
      "$HOME/.local/bin"
      "$HOME/.cargo/bin"
    ];
    sessionVariables = {
      # _JAVA_AWT_WM_NONREPARENTING = 1;
      DOCKER_CONFIG = "$HOME/.config/docker";
      NIXPKGS_ALLOW_UNFREE = "1";
      EDITOR = "nvim";
      GTK_THEME = "Adwaita:dark";
      LESSHISTFILE = "$XDG_STATE_HOME/less/history";
      QT_QPA_PLATFORM = "wayland";
      # QT_QPA_PLATFORMTHEME and QT_STYLE_OVERRIDE are set by the `qt` module
      # below (which also installs the adwaita style plugins and exports the
      # vars to the systemd user session so services like copyq pick them up).
      # SDL_VIDEODRIVER = "wayland";
      TZ = "America/New_York";
      # XDG_CURRENT_DESKTOP = "sway";
      # XDG_SESSION_DESKTOP = "sway";
      # XDG_SESSION_TYPE = "wayland";
    };
    stateVersion = "25.05";
    username = "jordan";
  };

  # Force Adwaita Dark on native (non-flatpak) Qt apps such as copyq and any
  # rpm/system Qt apps. Sets QT_STYLE_OVERRIDE=adwaita-dark +
  # QT_QPA_PLATFORMTHEME=adwaita, installs the adwaita-qt/adwaita-qt6 style
  # plugins, and exports these to both the shell and the systemd user session
  # (so the copyq user service, which does not read hm-session-vars.sh, still
  # finds the style). Flatpak Qt apps are themed separately in flatpak.nix.
  qt = {
    enable = true;
    platformTheme.name = "adwaita";
    style.name = "adwaita-dark";
  };

  # COSMIC's XWayland never mirrors the Wayland clipboard onto the X11
  # selection CopyQ watches, so the default X backend misses copies made in
  # native Wayland apps. COSMIC implements ext-data-control, so run natively.
  # (Not in hm-workstation.nix: tux is GNOME, which has no data-control.)
  services.copyq.forceXWayland = false;

  imports = [
    ../../modules/home-manager/hm-all.nix
    ../../modules/home-manager/hm-workstation.nix
    ../../modules/home-manager/caps-escape.nix
    ./refresh-rate.nix
    ./system-apply.nix
    # ../../modules/home-manager/i3status.nix
    # ../../modules/home-manager/kanata.nix
    # ../../modules/home-manager/kanshi.nix
    # ../../modules/home-manager/nvim-deps.nix
    # ../../modules/home-manager/zellij.nix
  ];

  # Flatpak apps for this host (shared flatpak config lives in
  # modules/home-manager/flatpak.nix; apps are declared per host).
  services.flatpak.packages = [
    "app.grayjay.Grayjay"
    "com.brave.Browser"
    "com.getmailspring.Mailspring"
    # "com.github.PintaProject.Pinta"
    "com.github.tchx84.Flatseal"
    "com.nextcloud.desktopclient.nextcloud"
    "dev.deedles.Trayscale"
    "md.obsidian.Obsidian"
    "org.gajim.Gajim"
    "org.gnome.Calculator"
    "org.gnome.Loupe"
    "org.gnome.Papers"
    "org.mozilla.firefox"
    "org.onlyoffice.desktopeditors"
    "org.signal.Signal"
    "org.videolan.VLC"
    # Night light: bundle-only app (no Flathub ref). Pinned to a release;
    # bump url + hash together to move it.
    {
      appId = "io.github.cosmic_ext_nightlight";
      sha256 = "sha256-qUGNWW673e8mClvpt4tHcSlFZ9IMspC7LacBWLyuIug=";
      bundle = "${pkgs.fetchurl {
        name = "cosmic-ext-nightlight-0.7.0.flatpak";
        url = "https://github.com/cosmic-nightlight/cosmic-ext-nightlight/releases/download/v0.7.0/cosmic-ext-nightlight-0.7.0.flatpak";
        hash = "sha256-qUGNWW673e8mClvpt4tHcSlFZ9IMspC7LacBWLyuIug=";
      }}";
    }
  ];

  # Flatpak Qt dark-theme override, pine-specific. The shared flatpak.nix sets
  # QT_QPA_PLATFORMTHEME=gnome (works on tux/GNOME). On COSMIC that leaves Qt
  # flatpaks light: no "gnome" plugin in the KDE runtime, and neither the
  # xdg-desktop-portal theme nor the QT_STYLE_OVERRIDE=Adwaita-Dark style hands
  # a Qt5 app (e.g. VLC) a dark palette. The one path that works is the KDE
  # runtime's own "kde" platform theme (plasma-integration), which reads
  # ~/.config/kdeglobals — and COSMIC already writes a dark "CosmicDark" scheme
  # there, exposed to the sandbox via the shared override's kdeglobals:ro mount.
  # (Verified dark for VLC/Qt5 and kcalc/Qt6 by screenshot pixel-sampling.)
  services.flatpak.overrides.global.Environment.QT_QPA_PLATFORMTHEME =
    pkgs.lib.mkForce "kde";

  # Mailspring's installed flatpak is missing the org.freedesktop.secrets bus
  # permission its upstream manifest declares, so it cannot reach the keyring.
  services.flatpak.overrides."com.getmailspring.Mailspring"."Session Bus Policy" =
    { "org.freedesktop.secrets" = "talk"; };

  programs = {
    bat = {
      enable = true;
      config = {
        theme = "Visual Studio Dark+";
      };
    };
    direnv = {
      enable = true;
      nix-direnv.enable = true;
      enableZshIntegration = true;
      silent = true;
    };
    fzf.enable = false;
    # fuzzel.enable = true;
    # gh.enable = true;
    git.enable = true;
    gpg = {
      enable = true;
      homedir = "${config.xdg.dataHome}/gnupg";
    };
    home-manager.enable = true;
    # i3status-rust.enable = true;
    jq.enable = true;
    lsd.enable = true;
    mise.enable = false;
    ssh = {
      enable = true;
      enableDefaultConfig = false;
      settings."*".addKeysToAgent = "yes";
      settings."*".forwardAgent = true;
      extraConfig = ''
        StrictHostKeyChecking=no
      '';
    };
    starship = {
      enable = true;
      enableZshIntegration = true;
      settings = {
        directory = {
          truncation_length = 8;
          truncation_symbol = ".../";
          repo_root_style = "purple";
        };
        gcloud = {
          disabled = true;
        };
      };
    };
    # waybar.enable = true;
    yazi = {
      enable = true;
      enableZshIntegration = true;
      shellWrapperName = "y";
    };
    zoxide = {
      enable = true;
      enableZshIntegration = true;
    };
    zsh = {
      initContent = ''
        # Source home-manager session variables (needed for standalone home-manager)
        # Unset guard to force re-sourcing with latest variables
        unset __HM_SESS_VARS_SOURCED
        source "$HOME/.nix-profile/etc/profile.d/hm-session-vars.sh"

        # start ssh agent and add key to agent
        eval "$(ssh-agent)" > /dev/null
        ssh-add -q ~/.ssh/ssh_id_ed25519_jordan_bravo
      '';
      # profileExtra = ''
      #   # automatically start sway
      #   if [ -z "$WAYLAND_DISPLAY" ] && [ -n "$XDG_VTNR" ] && [ "$XDG_VTNR" -eq 1 ] ; then
      #       exec sway
      #   fi
      # '';
      # shellAliases come from ../../modules/home-manager/zsh.nix (shared)
    };
  };

  services = {
    gnome-keyring = {
      enable = false;
      components = [
        "pkcs11"
        "secrets"
        "ssh"
      ];
    };
    gpg-agent = {
      enable = true;
      enableZshIntegration = true;
      # Cache TTLs are in SECONDS. Fedora 45 COSMIC dropped gnome-keyring, so
      # the secret service no longer stores the passphrase and every signing
      # prompt fell through to curses; the agent cache is now the only thing
      # that remembers it. (Was maxCacheTtl = 4, i.e. 4 seconds.)
      defaultCacheTtl = 28800; # 8h
      maxCacheTtl = 604800; # 7d
      pinentry.package = pkgs.pinentry-gnome3;
      verbose = true;
    };
    udiskie = {
      enable = false;
      tray = "never";
    };
  };
  # systemd.user.targets = {
  #   sway-session = {
  #     Unit = {
  #       Description = "sway compositor session";
  #       Documentation = "man:systemd.special(7)";
  #       BindsTo = "graphical-session.target";
  #       Wants = "graphical-session-pre.target";
  #       After = "graphical-session-pre.target";
  #     };
  #   };
  # };
  # Flatpak auto-update is handled declaratively by nix-flatpak
  # (services.flatpak.update.auto in modules/home-manager/flatpak.nix), so the
  # old imperative flatpak-update systemd service/timer is no longer needed.
  targets.genericLinux.enable = true;
  xdg = {
    enable = true;
    configHome = "${config.home.homeDirectory}/.config";
    # Adwaita Dark palette for Qt apps that use the KDE "kde" platform theme
    # (all our KDE-runtime Qt flatpaks, via QT_QPA_PLATFORMTHEME=kde above).
    # This replaces COSMIC's own CosmicDark kdeglobals; COSMIC's UI is GTK/iced
    # and does not read kdeglobals, so only Qt apps are affected. See the header
    # of ./kdeglobals for the full rationale.
    configFile."kdeglobals".source = ./kdeglobals;
    # Start Trayscale (flatpak) in the tray on login. It has no autostart
    # setting of its own; systemd's XDG autostart generator turns this into
    # app-dev.deedles.Trayscale@autostart.service.
    configFile."autostart/dev.deedles.Trayscale.desktop".text = ''
      [Desktop Entry]
      Type=Application
      Name=Trayscale
      Icon=dev.deedles.Trayscale
      Exec=/usr/bin/flatpak run dev.deedles.Trayscale --hide-window
      Terminal=false
      X-Flatpak=dev.deedles.Trayscale
    '';
    desktopEntries = {
      # cursor = {
      #   name = "Cursor Editor";
      #   genericName = "Editor";
      #   comment = "AI Powered Code Editor";
      #   exec = "${config.home.homeDirectory}/apps/cursor/run-cursor.sh";
      # };
      # "com.mitchellh.ghostty" = {
      #   name = "Ghostty";
      #   genericName = "Terminal Emulator";
      #   comment = "Fast, native, feature-rich terminal emulator pushing modern features";
      #   exec = "nixGLIntel ghostty";
      #   icon = "ghostty";
      #   categories = [ "System" "TerminalEmulator" ];
      # };
      # kitty = {
      #   name = "Kitty";
      #   genericName = "Terminal Emulator";
      #   comment = "Fast, feature-rich, GPU based terminal";
      #   exec = "nixGLIntel kitty";
      #   icon = "kitty";
      #   categories = [ "System" "TerminalEmulator" ];
      # };
      # "org.wezfurlong.wezterm" = {
      #   name = "Wezterm";
      #   comment = "Wez's Terminal Emulator";
      #   exec = "nixGLIntel wezterm --cwd .";
      #   icon = "org.wezfurlong.wezterm";
      #   categories = [
      #     "System"
      #     "TerminalEmulator"
      #     "Utility"
      #   ];
      # };
      # sparrow-desktop = {
      #   name = "Sparrow Testnet";
      #   genericName = "Bitcoin wallet";
      #   exec = "sparrow-desktop --network testnet";
      #   icon = "sparrow-desktop";
      #   categories = [ "Finance" ];
      #   mimeType = [ "application/psbt" ];
      # };
    };
    # Add diretories to XDG_DATA_DIRS
    systemDirs.data = [ "${config.home.homeDirectory}/.local/share/flatpak/exports/share" ];
  };

  home.file = {
    # Override pop-launcher's COSMIC windows plugin so open windows (e.g. a
    # terminal or browser tab titled "obsidian") rank below apps. Same dir name
    # in ~/.local/share shadows the system plugin in /usr/libexec.
    pop-launcher-cosmic-toplevel = {
      target = ".local/share/pop-launcher/plugins/cosmic_toplevel/plugin.ron";
      enable = true;
      text = ''
        (
            name: "COSMIC Windows",
            description: "Active windows controllable via Cosmic",
            query: (persistent: true, priority: Low),
            bin: (path: "/usr/libexec/pop-launcher/plugins/cosmic_toplevel/cosmic-toplevel"),
            icon: Name("focus-windows-symbolic"),
            long_lived: true,
        )
      '';
    };
    dino-font-size-config = {
      target = ".var/app/im.dino.Dino/config/gtk-4.0/gtk.css";
      enable = true;
      text = ''
        @import "colors.css";
        window.dino-main {
          font-size: 26px;
        }

        window.dino-main .dino-conversation {
          font-size: 26px;
        }
      '';
    };
    ghostty-config = {
      target = ".config/ghostty/config";
      enable = true;
      text = ''
        background = 222222
        font-family = FiraCodeNerdFont
        font-size = 14
        window-decoration = false
      '';
    };
    vimrc = {
      target = ".vimrc";
      enable = true;
      text = ''
        set ignorecase smartcase
        autocmd InsertEnter * set nu nornu
        autocmd InsertLeave * set nu rnu
      '';
    };
    # nextcloud-desktop-entry = {
    #   target = ".local/share/applications/com.nextcloud.desktopclient.nextcloud.desktop";
    #   enable = true;
    #   text = ''
    #     [Desktop Entry]
    #     Categories=Utility;X-SuSE-SyncUtility;
    #     Type=Application
    #     Exec=flatpak run com.nextcloud.desktopclient.nextcloud
    #     Name=Nextcloud Desktop
    #     Comment=Nextcloud desktop synchronization client
    #     GenericName=Folder Sync
    #     Icon=com.nextcloud.desktopclient.nextcloud
    #     Keywords=Nextcloud;syncing;file;sharing;
    #     X-GNOME-Autostart-Delay=3
    #     MimeType=application/vnd.nextcloud;x-scheme-handler/nc;
    #     SingleMainWindow=true
    #     Actions=Quit;
    #     Implements=org.freedesktop.CloudProviders
    #     X-Flatpak=com.nextcloud.desktopclient.nextcloud
    #
    #     [org.freedesktop.CloudProviders]
    #     BusName=com.nextcloudgmbh.Nextcloud
    #     ObjectPath=/com/nextcloudgmbh/Nextcloud
    #     Exec=/usr/bin/flatpak run --branch=stable --arch=x86_64 com.nextcloud.desktopclient.nextcloud
    #
    #     [Desktop Action Quit]
    #     Exec=/usr/bin/flatpak run --branch=stable --arch=x86_64 --command=nextcloud com.nextcloud.desktopclient.nextcloud --quit
    #     Name=Quit Nextcloud
    #     Icon=nextcloud
    #   '';
    # };
    # signal-desktop-entry = {
    #   target = ".local/share/applications/org.signal.Signal.desktop";
    #   enable = true;
    #   text = ''
    #     [Desktop Entry]
    #     Name=Signal
    #     Exec=flatpak run org.signal.Signal --use-tray-icon --no-sandbox %U --enable-features=UseOzonePlatform,WaylandWindowDecorations --ozone-platform=wayland
    #     Terminal=false
    #     Type=Application
    #     Icon=org.signal.Signal
    #     StartupWMClass=Signal
    #     Comment=Private messaging from your desktop
    #     MimeType=x-scheme-handler/sgnl;x-scheme-handler/signalcaptcha;
    #     Categories=Network;InstantMessaging;Chat;
    #     X-Desktop-File-Install-Version=0.28
    #     X-Flatpak-RenamedFrom=signal-desktop.desktop;
    #     X-Flatpak=org.signal.Signal
    #   '';
    # };
  };
}
