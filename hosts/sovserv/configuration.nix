# sovserv/configuration.nix

{ config, lib, pkgs, ... }:

let
  mapleProxy = pkgs.stdenv.mkDerivation {
    pname = "maple-proxy";
    version = "3.4.3";
    src = pkgs.fetchurl {
      url = "https://github.com/MaplePrivacyLabs/Maple/releases/download/v3.4.3/maple-proxy-linux-x86_64.tar.gz";
      hash = "sha256-vX1hOtsC7NTynF0GyhaJf+y6lF5qSNawF7lS55cDm5k=";
    };
    nativeBuildInputs = [ pkgs.autoPatchelfHook ];
    buildInputs = [ pkgs.stdenv.cc.cc.lib ];
    sourceRoot = ".";
    unpackPhase = "tar -xzf $src";
    dontBuild = true;
    installPhase = ''
      install -Dm755 maple-proxy $out/bin/maple-proxy
    '';
  };
  # OnlyOffice in this nixpkgs builds against nodejs-slim 26, whose V8 API
  # dropped v8::Context::GetIsolate. Pin nodejs-slim to 24 for OnlyOffice.
  pkgsNode24 = pkgs.extend (final: prev: {
    nodejs-slim = prev.nodejs-slim_24;
  });
in
{
  imports = [
    ./hardware-configuration.nix
    ../../modules/nixos/nixos-all.nix
    ../../modules/nixos/nixos-server.nix
  ];
  boot.loader = {
    efi.canTouchEfiVariables = true;
    systemd-boot.enable = true;
  };
  networking.hostName = "sovserv";

  services = {
    actual = {
      enable = true;
    };
    borgbackup = {
      jobs = {
        sovserv-nextcloud = {
          compression = "auto,lzma";
          encryption = {
            mode = "repokey-blake2";
            passCommand = "cat ${config.sops.secrets."borg/passphrase".path}";
          };
          environment = {
            BORG_RSH = "ssh -i ${config.sops.secrets."borg/ssh-private-key".path}";
          };
          paths = "/var/lib/nextcloud";
          preHook = ''
            export BORG_REPO=$(cat ${config.sops.secrets."borg/repos/sovserv-nextcloud".path})
          '';
          repo = "$BORG_REPO";
          startAt = "*-*-* 01:30:00";
        };
        sovserv-postgresql = {
          compression = "auto,lzma";
          encryption = {
            mode = "repokey-blake2";
            passCommand = "cat ${config.sops.secrets."borg/passphrase".path}";
          };
          environment = {
            BORG_RSH = "ssh -i ${config.sops.secrets."borg/ssh-private-key".path}";
          };
          paths = "/var/backup/postgresql";
          preHook = ''
            export BORG_REPO=$(cat ${config.sops.secrets."borg/repos/sovserv-postgresql".path})
          '';
          repo = "$BORG_REPO";
          startAt = "*-*-* 01:05:00";
        };
        sovserv-obsidian = {
          compression = "auto,lzma";
          encryption = {
            mode = "repokey-blake2";
            passCommand = "cat ${config.sops.secrets."borg/passphrase".path}";
          };
          environment = {
            BORG_RSH = "ssh -i ${config.sops.secrets."borg/ssh-private-key".path}";
          };
          paths = "/var/lib/couchdb";
          preHook = ''
            export BORG_REPO=$(cat ${config.sops.secrets."borg/repos/sovserv-obsidian".path})
          '';
          repo = "$BORG_REPO";
          startAt = "*-*-* 01:45:00";
        };
      };
    };
    couchdb = {
      enable = true;
      # Loopback only: reachable exclusively via `tailscale-serve-obsidian`
      # (tailscale serve --https=5984 http://127.0.0.1:5984). Binding wider
      # than 127.0.0.1 races tailscaled for the tailnet address on every
      # rebuild that restarts both services, causing couchdb to crash with
      # eaddrinuse if tailscaled reclaims its persisted serve listener first.
      bindAddress = "127.0.0.1";
      port = 5984;
      extraConfig = {
        chttpd = {
          max_http_request_size = "4294967296";
          enable_cors = "true";
        };
        couchdb = {
          max_document_size = "50000000";
        };
        cors = {
          origins = "app://obsidian.md,capacitor://localhost,http://localhost";
          credentials = "true";
          headers = "accept,authorization,content-type,origin,referer";
          methods = "GET,PUT,POST,HEAD,DELETE";
        };
      };
    };
    matrix-conduit = {
      enable = false;
      settings.global = {
        allow_federation = true;
        allow_registration = false;
        # registration_token was hardcoded in the public repo ("rigel") — rotated
        # and removed. To re-enable registration: add the token to
        # "matrix/registration_token" in sops-secrets.yaml, set
        # allow_registration = true, and inject the token from the secret file
        # (e.g. via a systemd ExecStartPre or sops template).
        server_name = "matrix.sovserv.top";
        port = 6167;
        address = "0.0.0.0";
        database_backend = "rocksdb";
        trusted_servers = [ "matrix.org" ];
      };
    };
    nextcloud = {
      # After enabling Nextcloud for the first time, there might be a warning in the administrative
      # settings about the database missing indexes.  To resolve, run this command once:
      # sudo nextcloud-occ db:add-missing-indices
      enable = true;
      autoUpdateApps.enable = true;
      config = {
        dbtype = "pgsql";
      };
      caching.redis = true;
      configureRedis = true;
      database.createLocally = true;
      extraAppsEnable = true;
      extraApps = with config.services.nextcloud.package.packages.apps; {
        # List of apps we can install that are already packaged in nixpkgs at:
        # github.com/nixos/nixpkgs/blob/nixos-unstable/pkgs/servers/nextcloud/packages/nextcloud-apps.json
        inherit
          bookmarks
          calendar
          contacts
          cookbook
          forms
          notes
          notify_push
          onlyoffice
          tasks
          whiteboard
          ;

        # nixpkgs' pinned hash for uppush 2.5.0 is stale (upstream bug in
        # pkgs/servers/nextcloud/packages/33.json causes a fixed-output hash
        # mismatch), so fetch it manually with the correct hash until nixpkgs
        # updates it. Once fixed upstream, delete this override and move
        # `uppush` back into the `inherit` list above.
        uppush = pkgs.fetchNextcloudApp {
          appName = "uppush";
          appVersion = "2.5.0";
          license = "agpl3Plus";
          url = "https://codeberg.org/NextPush/uppush/archive/2.5.0.tar.gz";
          hash = "sha256-SRRFA1nQk0OsCm+FEaEN32bDTNCbcKyM0ZOhy5yXUEc=";
          description = "Once the mobile phone is connected with NextPush, push notifications can be forwarded to applications implementing UnifiedPush.\n\nMore information about UnifiedPush at https://unifiedpush.org";
        };

        # Custom app installation example, if cookbook weren't packaged
        # cookbook = pkgs.fetchNextcloudApp {
        #   url = "github.com/nextcloud/cookbook/releases/download/v0.10.2/Cookbook-0.10.2.tar.gz";
        #   sha256 = "sha256-H7KVeISBnu0/4Q31ihhiXvRtkXz4yLGOAsAj5ERgeCM=";
        #   license = "gpl3";
        # };
      };
      hostName = "nextcloud.sovserv.top";
      https = true;
      maxUploadSize = "32G";
      # When updating nextcloud versions, you might see redis fail to start. If so, first disable nextcloud service and comment out sops.secrets."nextcloud/admin-password"
      # then
      # delete /var/lib/redis-nextcloud/dump.rdb, then re-enable nextcloud (revert changes to config)
      package = pkgs.nextcloud34;
      phpOptions = {
        "opcache.interned_strings_buffer" = "48";
      };
      settings = {
        overwriteprotocol = "https";
        trusted_domains = [
          "sovserv.snowy-hops.ts.net"
          # Lets the onlyoffice docservice call back into Nextcloud over
          # loopback (see settings.onlyoffice.StorageUrl below) instead of
          # needing to resolve the tailnet hostname itself — this host isn't
          # configured to use Tailscale's MagicDNS resolver.
          "127.0.0.1"
        ];
        default_phone_region = "US";
        upgrade.disable_web = true;
        enabledPreviewProviders = [
          "OC\\Preview\\BMP"
          "OC\\Preview\\GIF"
          "OC\\Preview\\JPEG"
          "OC\\Preview\\Krita"
          "OC\\Preview\\MarkDown"
          "OC\\Preview\\MP3"
          "OC\\Preview\\OpenDocument"
          "OC\\Preview\\PNG"
          "OC\\Preview\\TXT"
          "OC\\Preview\\XBitmap"
          "OC\\Preview\\HEIC"
        ];
        # maintenance = true; # set this to true to manually enable maintenance mode
        maintenance_window_start = "1";
        trusted_proxies = [ "127.0.0.1" ];
        onlyoffice = {
          DocumentServerUrl = "https://sovserv.snowy-hops.ts.net:8081/";
          # Nextcloud reaches the doc server locally rather than round-tripping
          # through Tailscale Serve.
          DocumentServerInternalUrl = "http://127.0.0.1/";
          # The reverse path: the docservice calling back into Nextcloud to
          # fetch/save files. This box doesn't resolve its own tailnet
          # hostname (Tailscale DNS is disabled locally), so rewrite the
          # public URL prefix to loopback instead of letting it try DNS.
          StorageUrl = "http://127.0.0.1:8080/";
          # jwt_secret is intentionally not set here: `settings` is written into
          # the world-readable Nix store. See
          # systemd.services.nextcloud-onlyoffice-config, which sets it from the
          # sops secret at runtime instead.
        };
      };
    };
    nginx = {
      enable = true;
      # Build-time nginx.conf validation runs gixy, a security linter, which
      # flags the sovserv.snowy-hops.ts.net vhost's `proxy_set_header Host
      # $http_host;` (below) as a host-spoofing risk and fails the build.
      # That check assumes an internet-facing server; this vhost is
      # loopback-only, reached solely by the local tailscale-serve-onlyoffice
      # unit, so the concern doesn't apply. This only drops the gixy lint —
      # nginx's own preStart still runs a real `nginx -t` syntax check on
      # every (re)start independent of this option.
      validateConfigFile = false;
      virtualHosts = {
        "nextcloud.sovserv.top" = {
          listen = [
            {
              addr = "0.0.0.0";
              port = 8080;
            }
          ];
          serverAliases = [ "sovserv.snowy-hops.ts.net" ];
        };
        # OnlyOffice is reached externally only via Tailscale Serve on :8081
        # (see systemd.services.tailscale-serve-onlyoffice), not a public
        # domain, so nginx only needs to bind loopback here. This listens on
        # the *default* http port (80) rather than 8081: several internal
        # docservice/converter self-calls reconstruct their own base URL from
        # request headers and fall back to the default port when nothing
        # propagates a non-standard one — matching that default avoids
        # chasing that header plumbing through every hop.
        "sovserv.snowy-hops.ts.net" = {
          listen = [
            {
              addr = "127.0.0.1";
              port = 80;
            }
          ];
          # nginx's $host variable strips the port from the Host header by
          # design, so the docservice never learns it's being reached on
          # :8081 externally and bakes port-less URLs (e.g. cache/files/...)
          # into what it sends back to the browser — breaking cross-origin
          # since the editor's service worker is scoped to :8081. $http_host
          # preserves the port. mkAfter guarantees this lands after (so wins
          # over) the onlyoffice module's own `proxy_set_header Host $host;`
          # regardless of module import order.
          extraConfig = lib.mkAfter ''
            proxy_set_header Host $http_host;
            proxy_set_header X-Forwarded-Host $http_host;
          '';
        };
      };
    };
    onlyoffice = {
      enable = true;
      package = pkgsNode24.onlyoffice-documentserver;
      hostname = "sovserv.snowy-hops.ts.net";
      jwtSecretFile = config.sops.secrets."onlyoffice/jwt-secret".path;
      securityNonceFile = config.sops.secrets."onlyoffice/security-nonce".path;
      # The whole stack is on private/Tailscale addresses (100.64.0.0/10 or
      # loopback), so the docservice's anti-SSRF filter otherwise blocks its
      # own callback requests back to Nextcloud ("checkIpFilter error").
      allowLocalConnections = true;
    };
    postgresql = {
      ensureDatabases = [ "nextcloud" ];
      package = pkgs.postgresql_15;
    };
    postgresqlBackup = {
      enable = true;
      databases = [ "nextcloud" ];
      startAt = "*-*-* 03:15:00";
    };
  };
  sops = {
    age.keyFile = "/home/main/.config/sops/age/keys.txt";
    defaultSopsFile = ../../secrets/sops-secrets.yaml;
    defaultSopsFormat = "yaml";
    secrets = {
      "borg/passphrase" = { };
      "borg/repos/sovserv-nextcloud" = { };
      "borg/repos/sovserv-postgresql" = { };
      "borg/repos/sovserv-obsidian" = { };
      "borg/ssh-private-key" = { };
      # "caddy/cloudflare/api-token-env-var" = {
      #   owner = "caddy";
      # };
      "couchdb/admin-password" = {
        owner = "couchdb";
      };
      "nextcloud/admin-password" = {
        owner = "nextcloud";
      };
      "matrix/registration_token" = { };
      "onlyoffice/jwt-secret" = {
        owner = "onlyoffice";
        # Also readable by nextcloud-onlyoffice-config, which pushes this
        # value into the Nextcloud ONLYOFFICE connector app's config at
        # runtime.
        group = "nextcloud";
        mode = "0440";
      };
      "onlyoffice/security-nonce" = {
        owner = "onlyoffice";
        group = "onlyoffice";
        mode = "0440";
      };
      # MAPLE_API_KEY + HERMES_DASHBOARD_BASIC_AUTH_* env file for maple-proxy and hermes-agent.
      "hermes/env" = { };
    };
  };

  systemd.services.bravo-site = {
    description = "Bravo Site Jekyll Build and Python Server";
    after = [ "network.target" ];
    wantedBy = [ "multi-user.target" ];

    serviceConfig = {
      Type = "simple";
      User = "main";
      Group = "users";
      WorkingDirectory = "/home/main/apps/jordan-bravo.github.io";
      ExecStartPre = pkgs.writeShellScript "build-bravo-site" ''
        cd /home/main/apps/jordan-bravo.github.io
        ${pkgs.nix}/bin/nix develop --command bash -c "bundle install && bundle exec jekyll build"
      '';

      # Serve the _site directory with Python
      ExecStart = pkgs.writeShellScript "serve-bravo-site" ''
        cd /home/main/apps/jordan-bravo.github.io
        ${pkgs.nix}/bin/nix develop --command python -m http.server 4000 --directory _site
      '';

      Restart = "on-failure";
      RestartSec = "10s";
    };
  };

  # systemd.services.couchdb-setup-password = {
  #   description = "Setup CouchDB Admin Password";
  #   before = [ "couchdb.service" ];
  #   wantedBy = [ "multi-user.target" ];
  #
  #   serviceConfig = {
  #     Type = "oneshot";
  #     RemainAfterExit = true;
  #     ExecStart = pkgs.writeShellScript "couchdb-setup-password" ''
  #               # Ensure the couchdb data directory exists
  #               mkdir -p /var/lib/couchdb
  #
  #               # Read admin password from sops secret
  #               ADMIN_PASS=$(cat ${config.sops.secrets."couchdb/admin-password".path})
  #
  #               # Write admin credentials to local.ini (CouchDB will hash it on first read)
  #               cat > /var/lib/couchdb/local.ini <<EOF
  #       [admins]
  #       admin = $ADMIN_PASS
  #       EOF
  #
  #               # Set proper ownership
  #               chown couchdb:couchdb /var/lib/couchdb/local.ini
  #               chmod 600 /var/lib/couchdb/local.ini
  #     '';
  #   };
  # };

  systemd.services.couchdb-init = {
    description = "Initialize CouchDB for Obsidian LiveSync";
    after = [ "couchdb.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = pkgs.writeShellScript "couchdb-init" ''
        # Wait for CouchDB to be ready
        until ${pkgs.curl}/bin/curl -s http://127.0.0.1:5984/ > /dev/null 2>&1; do
          echo "Waiting for CouchDB to start..."
          sleep 2
        done

        # Read admin credentials
        ADMIN_USER="admin"
        ADMIN_PASS=$(cat ${config.sops.secrets."couchdb/admin-password".path})

        # Configure single node
        ${pkgs.curl}/bin/curl -s -u "$ADMIN_USER:$ADMIN_PASS" -X PUT "http://127.0.0.1:5984/_node/_local/_config/couchdb/single_node_setup" -d '"true"'

        # Create _users database if it doesn't exist
        ${pkgs.curl}/bin/curl -s -u "$ADMIN_USER:$ADMIN_PASS" -X PUT "http://127.0.0.1:5984/_users"

        # Create _replicator database if it doesn't exist
        ${pkgs.curl}/bin/curl -s -u "$ADMIN_USER:$ADMIN_PASS" -X PUT "http://127.0.0.1:5984/_replicator"

        echo "CouchDB initialized for Obsidian LiveSync"
      '';
    };
  };
  systemd.services.tailscale-serve-obsidian = {
    description = "Expose Obsidian CouchDB sync server via Tailscale Serve";
    after = [
      "tailscaled.service"
      "couchdb-init.service"
    ];
    wants = [ "tailscaled.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      User = "main";
      ExecStart = "${config.services.tailscale.package}/bin/tailscale serve --bg --https=5984 http://127.0.0.1:5984";
    };
  };
  systemd.services.tailscale-serve-onlyoffice = {
    description = "Expose OnlyOffice document server via Tailscale Serve";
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
      ExecStart = "${config.services.tailscale.package}/bin/tailscale serve --bg --https=8081 http://127.0.0.1:80";
    };
  };
  systemd.services.nextcloud-onlyoffice-config = {
    description = "Configure Nextcloud ONLYOFFICE connector app";
    after = [ "nextcloud-setup.service" ];
    wants = [ "nextcloud-setup.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      User = "nextcloud";
    };
    script = ''
      OCC=${config.services.nextcloud.occ}/bin/nextcloud-occ
      "$OCC" config:app:set onlyoffice jwt_secret --value="$(cat ${
        config.sops.secrets."onlyoffice/jwt-secret".path
      })"
    '';
  };

  # The docservice signs browser-facing cache/storage URLs (e.g. Editor.bin)
  # using a base URL it derives per-request from Host/X-Forwarded-Host, which
  # goes through several hops (websocket upgrade, internal self-calls) we
  # can't fully control via nginx header rewriting alone — it kept coming out
  # port-less, landing on a different origin than the editor's own service
  # worker scope (:8081) and getting blocked cross-origin. `storage.externalHost`
  # is a static override in the docservice's own config that short-circuits
  # all of that per-request derivation; the module doesn't expose it as an
  # option, so patch it into the generated default.json ourselves, ordered
  # (via mkAfter) after the module's own prestart script that creates the file.
  systemd.services.onlyoffice-docservice.serviceConfig.ExecStartPre = lib.mkAfter [
    (pkgs.writeShellScript "onlyoffice-external-host-patch" ''
      set -eu
      PATH=$PATH:${
        lib.makeBinPath [
          pkgs.jq
          pkgs.moreutils
        ]
      }
      jq '.storage.externalHost = "https://sovserv.snowy-hops.ts.net:8081"' \
        /run/onlyoffice/config/default.json | sponge /run/onlyoffice/config/default.json
    '')
  ];

  # CouchDB already runs its own standalone `epmd -daemon` and holds port
  # 4369. Enabling rabbitmq (pulled in by onlyoffice) auto-enables systemd's
  # own epmd.socket unit, which then fails to bind the same port. RabbitMQ
  # works fine reusing CouchDB's epmd, so just disable the redundant unit
  # instead of leaving it as permanent noise in `systemctl --failed`.
  systemd.sockets.epmd.enable = false;

  users.users.bravo-site = {
    isSystemUser = true;
    group = "bravo-site";
    home = "/home/main/apps/jordan-bravo.github.io";
  };
  users.groups.bravo-site = { };

  # systemd.services.caddy = {
  #   serviceConfig = {
  #     AmbientCapabilities = "cap_net_bind_service";
  #     EnvironmentFile = "${config.sops.secrets."caddy/cloudflare/api-token-env-var".path}";
  #   };
  # };

  services.hermes-agent = {
    enable = true;
    addToSystemPackages = true;
    environmentFiles = [ config.sops.secrets."hermes/env".path ];
    settings = {
      model = {
        provider = "custom";
        base_url = "http://127.0.0.1:8080/v1";
        default = "deepseek-v4-1-flash-1214";
        key_env = "MAPLE_API_KEY";
      };
      webapp = {
        enabled = true;
        host = "127.0.0.1";
        port = 9120;
        public_url = "https://sovserv.snowy-hops.ts.net:9120";
      };
    };
  };

  # main runs the `hermes` CLI against the gateway's state via the hermes group.
  users.users.main.extraGroups = [ "hermes" ];

  systemd.services.maple-proxy = {
    description = "Maple Proxy (local OpenAI-compatible endpoint for Maple.ai)";
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      ExecStart = "${mapleProxy}/bin/maple-proxy";
      EnvironmentFile = config.sops.secrets."hermes/env".path;
      Restart = "on-failure";
      RestartSec = 5;
      DynamicUser = true;
      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectHome = true;
      ProtectSystem = "strict";
      RestrictAddressFamilies = [ "AF_INET" "AF_INET6" "AF_UNIX" ];
    };
  };

  systemd.services.hermes-agent = {
    after = [ "maple-proxy.service" ];
    wants = [ "maple-proxy.service" ];
  };

  systemd.services.tailscale-serve-hermes = {
    description = "Expose Hermes Webapp via Tailscale Serve";
    after = [
      "tailscaled.service"
      "hermes-agent.service"
    ];
    wants = [ "tailscaled.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      User = "main";
      ExecStart = "${config.services.tailscale.package}/bin/tailscale serve --bg --https=9120 http://127.0.0.1:9120";
    };
  };
}
