# Native (non-Nix) system configuration for pine, declared here and applied
# with `pine-apply-system` (sudo). home-manager cannot write /etc, and
# system-manager's /nix/store symlinks are default_t, which SELinux denies to
# system services, so the files live in ./system-files and are copied into
# place by the generated script. `hms` warns when the system has drifted.
#
# Hibernation rollout:
#   1. suspendThenHibernate = false  -> apply, reboot, test `systemctl hibernate`
#   2. suspendThenHibernate = true   -> apply; all suspends become
#      suspend-then-hibernate (2 h, battery only)
{ pkgs, lib, ... }:
let
  # Phase 4 of the hibernation plan. Leave false until a manual
  # `systemctl hibernate` + resume has worked.
  suspendThenHibernate = true; # manual hibernate + resume verified 2026-11-29

  swap = {
    subvol = "/var/swap";
    file = "/var/swap/swapfile";
    size = "32g";
    bytes = 32 * 1024 * 1024 * 1024;
  };
  fsUuid = "6a86b633-7240-4a5b-9f61-cce973cbef3d"; # btrfs inside LUKS

  # action: what to do after the file changes
  #   systemd = daemon-reload, udev = reload rules, tuned = restart tuned,
  #   sudoers = validate with visudo before installing, none = nothing
  files = [
    { dest = "/etc/tuned/ppd.conf"; mode = "0644"; action = "tuned"; }
    { dest = "/etc/tuned/profiles/performance-on-battery/tuned.conf"; mode = "0644"; action = "tuned"; }
    { dest = "/etc/udev/rules.d/60-pci-runtime-pm.rules"; mode = "0644"; action = "udev"; }
    { dest = "/etc/udev/rules.d/99-nvidia-disable.rules"; mode = "0644"; action = "udev"; }
    { dest = "/etc/systemd/system/var-swap-swapfile.swap"; mode = "0644"; action = "systemd"; }

    # Removed 2026-11-29: the 75/80 charge limit (and its full-charge helper).
    # It made the fuel gauge drift; the user chose default 100% charging.
    { dest = "/usr/local/bin/full-charge"; action = "none"; present = false; }
    { dest = "/etc/sudoers.d/full-charge"; action = "none"; present = false; }
    { dest = "/etc/systemd/system/multi-user.target.wants/battery-charge-limit.service"; action = "systemd"; present = false; }
    { dest = "/etc/systemd/system/battery-charge-limit.service"; action = "systemd"; present = false; }
    {
      dest = "/etc/systemd/sleep.conf.d/hibernate.conf";
      mode = "0644";
      action = "none";
      present = suspendThenHibernate;
    }
    {
      dest = "/etc/systemd/system/systemd-suspend.service.d/then-hibernate.conf";
      mode = "0644";
      action = "systemd";
      present = suspendThenHibernate;
    }
  ]
  # Removed 2026-11-29: leftovers of the July system-manager experiment. Unit
  # symlinks into /nix/store were never loadable (SELinux: default_t) and
  # caused init_t AVC denials on every daemon-reload; the GC root and profile
  # kept the old builds alive.
  ++ map (dest: { inherit dest; action = "systemd"; present = false; }) [
    "/etc/systemd/system/default.target.wants/system-manager.target"
    "/etc/systemd/system/system-manager.target.wants/suid-sgid-wrappers.service"
    "/etc/systemd/system/system-manager.target.wants/system-manager-path.service"
    "/etc/systemd/system/sysinit.target.wants/userborn.service"
    "/etc/systemd/system/sysinit-reactivation.target.requires/userborn.service"
    "/etc/systemd/system/run-wrappers.mount"
    "/etc/systemd/system/suid-sgid-wrappers.service"
    "/etc/systemd/system/sysinit-reactivation.target"
    "/etc/systemd/system/system-manager-path.service"
    "/etc/systemd/system/system-manager.target"
    "/etc/systemd/system/userborn.service"
  ]
  ++ map (dest: { inherit dest; action = "none"; present = false; }) [
    "/nix/var/nix/gcroots/system-manager-current"
    "/nix/var/nix/profiles/system-manager-profiles/system-manager"
    "/nix/var/nix/profiles/system-manager-profiles/system-manager-1-link"
    "/nix/var/nix/profiles/system-manager-profiles/system-manager-2-link"
  ];

  enableUnits = [ "var-swap-swapfile.swap" ];

  # ThinkPad charge thresholds kept by the embedded controller (they persist
  # across reboots, so they are enforced here). 0/100 = firmware default:
  # always charge to 100%.
  charge = {
    start = 0;
    end = 100;
  };
  disableUnits = [ "ModemManager.service" ];

  # Dependency checks (pine-apply-system --check warns if these disappear).
  # Profiles referenced by system-files/etc/tuned/ppd.conf and
  # performance-on-battery/tuned.conf.
  tunedProfiles = [
    "powersave"
    "balanced"
    "balanced-battery"
    "throughput-performance"
    "performance-on-battery"
  ];
  displayOutput = "eDP-1"; # must match refresh-rate.nix

  manifest = pkgs.writeText "pine-system-manifest" (
    lib.concatMapStrings (
      f:
      if f.present or true then
        "file\t${f.dest}\t${./system-files + f.dest}\t${f.mode}\t${f.action}\n"
      else
        "absent\t${f.dest}\t-\t-\t${f.action}\n"
    ) files
  );

  applySystem = pkgs.writeShellApplication {
    name = "pine-apply-system";
    runtimeInputs = [ ];
    text = ''
      MANIFEST=${manifest}
      ENABLE_UNITS=(${lib.escapeShellArgs enableUnits})
      DISABLE_UNITS=(${lib.escapeShellArgs disableUnits})
      SWAP_SUBVOL=${swap.subvol}
      SWAPFILE=${swap.file}
      SWAP_SIZE=${swap.size}
      SWAP_BYTES=${toString swap.bytes}
      FS_UUID=${fsUuid}
      TUNED_PROFILES=(${lib.escapeShellArgs tunedProfiles})
      DISPLAY_OUTPUT=${displayOutput}
      CHARGE_START=${toString charge.start}
      CHARGE_END=${toString charge.end}
    ''
    + builtins.readFile ./pine-apply-system.sh;
  };
in
{
  home.packages = [ applySystem ];

  # Read-only drift check on every `hms`; never changes the system.
  home.activation.pineSystemCheck = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if ! ${applySystem}/bin/pine-apply-system --check --quiet; then
      warnEcho "pine system config differs from hosts/pine/system-apply.nix, or an OS upgrade broke a dependency."
      warnEcho "Run 'pine-apply-system --check' for details, 'pine-apply-system' to apply."
    fi
  '';
}
