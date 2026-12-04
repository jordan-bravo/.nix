# Declarative flatpak management (nix-flatpak). Module injected in flake.nix;
# per-host apps go in that host's home.nix, not here.
{ pkgs, ... }:
let
  # KStyle.Adwaita is branch-locked and no-autodownload, so install the
  # matching branch for every installed KDE runtime.
  kstyleAdwaitaSync = pkgs.writeShellScript "flatpak-kstyle-adwaita-sync" ''
    set -eu
    flatpak=${pkgs.flatpak}/bin/flatpak
    $flatpak --user list --runtime --columns=application,branch \
      | ${pkgs.gawk}/bin/awk '$1 == "org.kde.Platform" { print $2 }' \
      | ${pkgs.coreutils}/bin/sort -u \
      | while read -r branch; do
          ref="org.kde.KStyle.Adwaita//$branch"
          if ! $flatpak --user info "$ref" >/dev/null 2>&1; then
            echo "Installing $ref"
            $flatpak --user install --noninteractive flathub "$ref" \
              || echo "warning: could not install $ref (no such branch on flathub yet?)" >&2
          fi
        done
  '';
in
{
  services.flatpak = {
    enable = true;
    # Flathub only; imperatively added remotes are left alone.
    remotes = [
      {
        name = "flathub";
        location = "https://dl.flathub.org/repo/flathub.flatpakrepo";
      }
    ];
    update.auto = {
      enable = true;
      onCalendar = "daily";
    };
    # Dark palette for Qt flatpaks; the gnome platform theme supplies none.
    overrides.global.Environment = {
      QT_QPA_PLATFORMTHEME = "gnome";
      QT_STYLE_OVERRIDE = "Adwaita-Dark";
    };
  };

  # Run the KStyle sync after each flatpak pass so new KDE branches get styled.
  systemd.user.services = {
    flatpak-kstyle-adwaita-sync = {
      Unit = {
        Description = "Install KStyle.Adwaita for each installed KDE runtime branch";
        After = [
          "flatpak-managed-install.service"
          "flatpak-managed-install-timer.service"
          "flatpak-user-update.service"
        ];
      };
      Service = {
        Type = "oneshot";
        ExecStart = "${kstyleAdwaitaSync}";
      };
    };
    flatpak-managed-install.Unit.Wants = [ "flatpak-kstyle-adwaita-sync.service" ];
    flatpak-managed-install-timer.Unit.Wants = [ "flatpak-kstyle-adwaita-sync.service" ];

    # A real `flatpak update`: nix-flatpak's timer only installs declared
    # apps, never undeclared apps or runtimes/extensions.
    flatpak-user-update = {
      Unit = {
        Description = "Update all user flatpaks (apps, runtimes, extensions)";
        Documentation = [ "man:flatpak-update(1)" ];
        # After nix-flatpak's pass so they don't race for the deploy lock.
        After = [ "flatpak-managed-install-timer.service" ];
        # New KDE branches need their KStyle.Adwaita extension.
        Wants = [ "flatpak-kstyle-adwaita-sync.service" ];
        # Retry past a busy deploy lock, but not forever.
        StartLimitIntervalSec = "6h";
        StartLimitBurst = 3;
      };
      Service = {
        Type = "oneshot";
        ExecStart = "${pkgs.flatpak}/bin/flatpak --user update --noninteractive";
        Restart = "on-failure";
        RestartSec = "30min";
        Nice = 19;
        IOSchedulingClass = "idle";
      };
    };
  };

  systemd.user.timers.flatpak-user-update = {
    Unit.Description = "Daily full flatpak update";
    Timer = {
      OnCalendar = "06:00";
      # Missed while off/asleep -> runs at next boot.
      Persistent = true;
      RandomizedDelaySec = "30m";
    };
    Install.WantedBy = [ "timers.target" ];
  };
}
