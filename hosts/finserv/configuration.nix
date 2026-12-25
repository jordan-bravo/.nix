{
  config,
  lib,
  pkgs,
  ...
}:

{
  imports = [
    ./hardware-configuration.nix
    ../../modules/nixos/nixos-all.nix
    ../../modules/nixos/nixos-server.nix
    ./i2pd-proto-compat.nix
    ./secrets.nix
  ];
  boot.loader = {
    efi.canTouchEfiVariables = true;
    systemd-boot.enable = true;
  };
  networking.hostName = "finserv";
  networking.firewall.allowedTCPPorts = [
    3030
    4040
    9090
    9735
    9736
    3001
  ];
  environment.systemPackages = with pkgs; [
    wireguard-tools
  ];

  # rustdress hardcodes a 300s invoice expiry (src/server/utils.rs) with no
  # config option for it. Submarine swap providers require the invoice to stay
  # payable long enough for the on-chain funding tx to confirm (>= 3600s), so
  # bump it to 2h.
  nixpkgs.overlays = [
    (final: prev: {
      rustdress = prev.rustdress.overrideAttrs (old: {
        postPatch = (old.postPatch or "") + ''
          substituteInPlace src/server/utils.rs \
            --replace-fail "expiry: 300," "expiry: 7200,"
        '';
      });
    })
  ];

  # nix.settings.trusted-users = [ "root" "main" ];

  ### nix-bitcoin section

  # Automatically generate all secrets required by services.
  # The secrets are stored in /etc/nix-bitcoin-secrets
  nix-bitcoin.generateSecrets = true;

  # Enable some services.
  services = {
    backups.enable = true; # backs up data to /var/lib/localBackups
    # borgbackup = {
    #   jobs = {
    #     finserv-cln = {
    #       compression = "auto,lzma";
    #       encryption = {
    #         mode = "repokey-blake2";
    #         passCommand = "cat ${config.sops.secrets."borg/passphrase".path}";
    #       };
    #       environment = {
    #         BORG_RSH = "ssh -i ${config.sops.secrets."borg/ssh-private-key".path}";
    #       };
    #       paths = "/var/backup/clightning";
    #       preHook = ''
    #         export BORG_REPO=$(cat ${config.sops.secrets."borg/repos/finserv-cln".path})
    #       '';
    #       repo = "$BORG_REPO";
    #       startAt = "*-*-* 01:30:00";
    #     };
    #   };
    # };
    bitcoind = {
      enable = true;
      extraConfig = ''
        onlynet=onion
      '';
      listen = true;
      tor = {
        proxy = lib.mkDefault true;
        enforce = lib.mkDefault true;
      };
      txindex = true;
    };
    ### CLIGHTNING
    # clightning = {
    #   enable = false; # Enable clightning, a Lightning Network implementation in C.
    #   # address = "<ip-address-here>";
    #   # == Plugins
    #   # See ../README.md (Features → clightning) for the list of available plugins.
    #   extraConfig = ''
    #     experimental-onion-messages
    #     experimental-offers
    #     experimental-dual-fund
    #     disable-mpp
    #   '';
    #   replication = {
    #     enable = true;
    #     local.directory = "/var/backup/clightning";
    #   };
    #   port = 9736;
    # };
    # == REST server
    # Set this to create a clightning REST onion service.
    # This also adds binary `lndconnect-clightning` to the system environment.
    # This binary creates QR codes or URLs for connecting applications to clightning
    # via the REST onion service.
    # You can also connect via WireGuard instead of Tor.
    # See ../docs/services.md for details.
    # clightning-rest = {
    #   enable = false;
    #   lndconnect = {
    #     enable = true;
    #     onion = false;
    #   };
    # };
    # Bind RPC/API/front-end services to loopback only. Access them remotely
    # via Tailscale (e.g. `tailscale serve`) or SSH port forwarding, not by
    # exposing them on 0.0.0.0.
    electrs = {
      enable = false;
      address = "127.0.0.1";
    };
    fulcrum = {
      enable = true;
      # Loopback only: reachable exclusively via `tailscale-serve-fulcrum`
      # (tailscale serve --tcp=50001 tcp://127.0.0.1:50001), which is what
      # Electrum clients like Sparrow connect to. The Electrum protocol on
      # 50001 is plaintext, so it must never be bound wider than 127.0.0.1 —
      # the tailnet (WireGuard) provides the transport encryption instead.
      address = "127.0.0.1";
      # extraConfig = ''
      #   admin = 0.0.0.0:9999
      # '';
    };
    liquidd = {
      enable = false;
    };
    # lnbits = {
    #   enable = false;
    #   host = "0.0.0.0";
    #   env = {
    #     # If setting these values declaritively doesn't work, set
    #     # them manually in the GUI under Server > Funding Sources
    #     LNBITS_BACKEND_WALLET_CLASS = "LndWallet";
    #     LND_GRPC_ENDPOINT = "127.0.0.1";
    #     LND_GRPC_PORT = "10009";
    #     LND_GRPC_CERT = "/etc/nix-bitcoin-secrets/lnd-cert";
    #     LND_GRPC_MACAROON = "/var/lib/lnd/chain/bitcoin/mainnet/admin.macaroon";
    #     # LNBITS_ADMIN_UI = "true";
    #     # Enable/Disable account creation for new users
    #     # LNBITS_ALLOW_NEW_ACCOUNTS = "true";
    #   };
    # };
    lnd = {
      enable = true;
      lndconnect.enable = true;
      # certificate.extraIPs = [ "<this-is-secret>" ]; # look in git-crypt-secrets.nix
      extraConfig = ''
        protocol.simple-taproot-chans=true
        alias=Antares
        # Enable keysend
        accept-amp=true
        accept-keysend=true
        # This next line is a workaround for a bug where the health check keeps failing and
        # then LND shuts down. See https://github.com/lightningnetwork/lnd/issues/4669
        healthcheck.chainbackend.attempts=0
        # required for LNDK (for bolt12 offers)
        protocol.custom-message=513
      '';
      # LNDK is a program that runs alongside LND and provides BOLT12 functionality, although
      # as of 2024-09-26 it cannot receive BOLT12 payments, it can only send them. Also,
      # there currently is a bug in the nixpkgs version of LND that is missing the
      # build flag for peersrpc, which LNDK requires. Commit 00f961d fixes it, but until
      # that commit makes it into unstable, the following override is a workaround:
      # package = config.nix-bitcoin.pkgs.lnd.overrideAttrs (old: {
      #   tags = old.tags ++ [ "peersrpc" ];
      # });
      rpcAddress = "127.0.0.1";
    };
    mempool = {
      enable = true;
      electrumServer = "fulcrum";
      frontend = {
        enable = true;
        address = "127.0.0.1";
        # nginxConfig = {};
      };
    };
    # nix-bitcoin's mempool websocket location redefines proxy headers but omits
    # X-Forwarded-Host/Server from recommendedProxySettings, which fails gixy
    nginx.virtualHosts."mempool".extraConfig =
      let
        snippets = config.services.mempool.frontend.nginxConfig;
        wsHeaders = "proxy_set_header X-Forwarded-Proto $scheme;";
      in
      lib.mkForce (
        snippets.staticContent
        + builtins.replaceStrings [ wsHeaders ] [
          ''
            ${wsHeaders}
                      proxy_set_header X-Forwarded-Host $host;
                      proxy_set_header X-Forwarded-Server $hostname;''
        ] snippets.proxyApi
      );
    tailscale.useRoutingFeatures = "client";
    tor = {
      enable = true;
      client.enable = true;
    };
  };

  nix-bitcoin = {
    onionServices = {
      bitcoind.enable = lib.mkDefault true;
      # Set this to create an onion service by which clightning can accept incoming connections
      # via Tor.
      # The onion service is automatically announced to peers.
      # clightning.public = true;
    };
    # When using nix-bitcoin as part of a larger NixOS configuration, set the following to enable
    # interactive access to nix-bitcoin features (like bitcoin-cli) for your system's main user
    operator = {
      enable = true;
      name = "main";
    };
  };

  # If you use a custom nixpkgs version for evaluating your system
  # (instead of `nix-bitcoin.inputs.nixpkgs` like in this example),
  # consider setting `useVersionLockedPkgs = true` to use the exact pkgs
  # versions for nix-bitcoin services that are tested by nix-bitcoin.
  # The downsides are increased evaluation times and increased system
  # closure size.
  #
  # You probably only want to enable this if a package build fails
  # nix-bitcoin.useVersionLockedPkgs = true;

  # WireGuard
  # networking.wg-quick.interfaces = {
  #   wg0.configFile = "${config.sops.secrets."wireguard/finserv/wg-conf".path}";
  # };

  sops = {
    age.keyFile = "/home/main/.config/sops/age/keys.txt";
    defaultSopsFile = ../../secrets/sops-secrets.yaml;
    defaultSopsFormat = "yaml";
    secrets = {
      "borg/passphrase" = { };
      "borg/repos/finserv-cln" = { };
      "borg/ssh-private-key" = { };
      "wireguard/finserv/wg-conf" = { };
      "wireguard/punk/ip" = { };
    };
    # templates = {
    #   "your-config-with-secret-file.toml".content = ''
    #     password = "${config.sops.placeholder."wireguard/punk/ip"}"
    #   '';
    # };
  };
  systemd.services = {
    # nix-bitcoin regenerates /etc/nix-bitcoin-secrets/lnd-cert when the SAN list
    # changes, but lnd only reads the cert at startup and its unit definition
    # doesn't change, so a rebuild would otherwise leave lnd serving the old
    # cert and clients (Zeus) failing certificate validation.
    lnd.restartTriggers = [
      (toString config.services.lnd.certificate.extraIPs)
      (toString config.services.lnd.certificate.extraDomains)
    ];
    listmaker-node-3030 = {
      after = [ "network.target" ];
      serviceConfig = {
        ExecStart = "${pkgs.nodejs_22}/bin/node /home/main/apps/listmaker-node-3030/build/index.js";
        Restart = "always";
        User = "main";
        Group = "users";
      };
      wantedBy = [ "multi-user.target" ];
    };
    listmaker-node-4040 = {
      after = [ "network.target" ];
      serviceConfig = {
        ExecStart = "${pkgs.nodejs_22}/bin/node /home/main/apps/listmaker-node-4040/build/index.js";
        Restart = "always";
        User = "main";
        Group = "users";
      };
      wantedBy = [ "multi-user.target" ];
    };
    lnd-connect-to-peers = {
      serviceConfig = {
        Type = "oneshot";
        User = "lnd";
        ExecStart = [
          # ACINQ
          "-${config.services.lnd.cli}/bin/lncli connect --perm 03864ef025fde8fb587d989186ce6a4a186895ee44a926bfc370e2c366597a3f8f@3.33.236.230:9735 2> /dev/null"
          # WalletOfSatoshi
          "-${config.services.lnd.cli}/bin/lncli connect --perm 035e4ff418fc8b5554c5d9eea66396c227bd429a3251c8cbc711002ba215bfc226@170.75.163.209:9735 2> /dev/null"
          # Boltz
          "-${config.services.lnd.cli}/bin/lncli connect --perm 026165850492521f4ac8abd9bd8088123446d126f648ca35e60f88177dc149ceb2@45.86.229.190:9735 2> /dev/null"
          # Kraken
          "-${config.services.lnd.cli}/bin/lncli connect --perm 02f1a8c87607f415c8f22c00593002775941dea48869ce23096af27b0cfdcc0b69@52.13.118.208:9735 2> /dev/null"
        ];
      };
    };
    lnd = {
      postStart = "chmod g+rx ${config.services.lnd.dataDir}/chain{,/bitcoin{,/${config.services.bitcoind.network}}}";
    };
    # rustdress provides lightning address and NIP-05 functionality
    # retrieve rustdress.toml from secrets manager, copy to /etc/rustdress/rustdress.toml
    # then make it part of lnd group: sudo chown root:lnd /etc/rustdress/rustdress.toml
    # then tighten permissions: sudo chmod 640 /etc/rustdress/rustdress.toml
    rustdress = {
      after = [
        "network.target"
        "lnd.service"
      ];
      wants = [ "lnd.service" ];
      serviceConfig = {
        ExecStart = "${pkgs.rustdress}/bin/rustdress -- --config /etc/rustdress/rustdress.toml";
        Restart = "always";
        User = "lnd";
      };
      wantedBy = [ "multi-user.target" ];
    };
    # Exposes Fulcrum's Electrum port on the tailnet so Sparrow (and other
    # Electrum clients) can reach finserv.snowy-hops.ts.net:50001. Uses --tcp
    # rather than --https because the Electrum protocol is raw TCP, not HTTP.
    tailscale-serve-fulcrum = {
      description = "Expose Fulcrum Electrum server via Tailscale Serve";
      after = [
        "tailscaled.service"
        "fulcrum.service"
      ];
      wants = [ "tailscaled.service" ];
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        User = "main";
        ExecStart = "${config.services.tailscale.package}/bin/tailscale serve --bg --tcp=50001 tcp://127.0.0.1:50001";
      };
    };
    # Exposes the mempool frontend (nix-bitcoin's nginx, bound to
    # 127.0.0.1:60845) on the tailnet so punk's public nginx reverse proxy can
    # reach it at finserv's tailnet address:60845. Raw TCP passthrough, so punk
    # keeps speaking plain HTTP to it exactly as before the loopback binding.
    tailscale-serve-mempool = {
      description = "Expose mempool frontend via Tailscale Serve";
      after = [
        "tailscaled.service"
        "nginx.service"
      ];
      wants = [ "tailscaled.service" ];
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        User = "main";
        ExecStart = "${config.services.tailscale.package}/bin/tailscale serve --bg --tcp=60845 tcp://127.0.0.1:60845";
      };
    };
  };
  systemd.timers = {
    lnd-connect-to-peers = {
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnCalendar = "*-*-* *:00:00";
        Unit = "lnd-connect-to-peers.service";
      };
    };
  };
}
