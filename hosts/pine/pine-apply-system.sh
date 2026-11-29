# pine-apply-system: converge pine's native (non-Nix) system config to what
# hosts/pine/system-apply.nix declares. Nix prepends the settings block
# (MANIFEST, ENABLE_UNITS, ...); see that file.
#
#   pine-apply-system            apply (re-runs itself with sudo)
#   pine-apply-system --check    report drift only, no changes; exit 1 on drift
#   pine-apply-system --check --quiet    same, no output (used by hm activation)
#
# Files are COPIED (not symlinked into /nix/store) and relabelled with
# restorecon, because SELinux on pine denies system services reading
# default_t store paths.

export PATH=/usr/bin:/usr/sbin

mode=apply quiet=0
for a in "$@"; do
  case "$a" in
    --check) mode=check ;;
    --quiet) quiet=1 ;;
    -h|--help) sed -n '2,9p' "$0"; exit 0 ;;
    *) echo "unknown argument: $a" >&2; exit 2 ;;
  esac
done

if [ "$mode" = apply ] && [ "$(id -u)" -ne 0 ]; then
  exec sudo "$(readlink -f "$0")" "$@"
fi
is_root=0; [ "$(id -u)" -eq 0 ] && is_root=1

drift=0 reboot_needed=0
reload_systemd=0 reload_udev=0 restart_tuned=0

say() { [ "$quiet" -eq 1 ] || printf '%s\n' "$*"; }
# status line: <state> <thing>
st() { say "$(printf '  %-10s %s' "$1" "$2")"; }
mark() {
  case "$1" in
    systemd) reload_systemd=1 ;;
    udev) reload_udev=1 ;;
    tuned) restart_tuned=1 ;;
  esac
}

# ok | missing | differs | unknown
file_state() {
  local dest=$1 src=$2 want_mode=$3 dir
  dir=$(dirname "$dest")
  if [ -d "$dir" ] && [ ! -x "$dir" ]; then echo unknown; return; fi
  if [ -L "$dest" ]; then echo differs; return; fi
  if [ ! -e "$dest" ]; then echo missing; return; fi
  if [ ! -r "$dest" ]; then echo unknown; return; fi
  if ! cmp -s "$src" "$dest"; then echo differs; return; fi
  if [ "$(stat -c '%a:%u:%g' "$dest")" != "${want_mode#0}:0:0" ]; then echo differs; return; fi
  echo ok
}

install_file() {
  local dest=$1 src=$2 want_mode=$3 action=$4 dir tmp
  dir=$(dirname "$dest")
  if [ ! -d "$dir" ]; then mkdir -p "$dir"; restorecon "$dir"; fi
  # Leading dot: ignored by sudo (sudoers.d), udev (*.rules), systemd and tuned.
  tmp=$(mktemp "$dir/.pine-apply.XXXXXX")
  cat "$src" >"$tmp"
  chmod "$want_mode" "$tmp"
  chown root:root "$tmp"
  if [ "$action" = sudoers ] && ! visudo -cqf "$tmp"; then
    rm -f "$tmp"
    echo "ERROR: $dest failed visudo validation, not installed" >&2
    exit 1
  fi
  mv -f "$tmp" "$dest"
  restorecon "$dest"
}

say "Files:"
while IFS=$'\t' read -r kind dest src want_mode action; do
  [ -n "$kind" ] || continue
  if [ "$kind" = file ]; then
    state=$(file_state "$dest" "$src" "$want_mode")
    case "$state" in
      ok) st ok "$dest" ;;
      unknown) st "needs-root" "$dest (cannot read as $(id -un))" ;;
      *)
        drift=1
        if [ "$mode" = apply ]; then
          install_file "$dest" "$src" "$want_mode" "$action"
          st installed "$dest (was $state)"
          mark "$action"
        else
          st "$state" "$dest"
        fi
        ;;
    esac
  else # absent
    dir=$(dirname "$dest")
    if [ -d "$dir" ] && [ ! -x "$dir" ]; then
      st "needs-root" "$dest (should be absent)"
    elif [ -e "$dest" ] || [ -L "$dest" ]; then
      drift=1
      if [ "$mode" = apply ]; then
        rm -f "$dest"
        # Only prune (empty) drop-in / dependency dirs and the old
        # system-manager profile dir; never standard dirs like
        # /usr/local/bin or /etc/sudoers.d.
        case "$dir" in
          /etc/systemd/system/*.service.d | /etc/systemd/sleep.conf.d | \
            /etc/systemd/system/*.wants | /etc/systemd/system/*.requires | \
            /nix/var/nix/profiles/system-manager-profiles)
            rmdir --ignore-fail-on-non-empty "$dir" 2>/dev/null || true
            ;;
        esac
        st removed "$dest"
        mark "$action"
      else
        st "present" "$dest (should be absent)"
      fi
    else
      st ok "$dest (absent)"
    fi
  fi
done <"$MANIFEST"

say "Swap file:"
subvol_ok=0
[ "$(stat -c %i "$SWAP_SUBVOL" 2>/dev/null)" = 256 ] && subvol_ok=1
fc_ok=0
grep -q ':swapfile_t:' <<<"$(matchpathcon -n "$SWAPFILE" 2>/dev/null || true)" && fc_ok=1
if [ "$subvol_ok" -eq 1 ] && [ "$fc_ok" -eq 1 ] && [ -e "$SWAPFILE" ]; then
  size=$(stat -c %s "$SWAPFILE")
  label=$(stat -c %C "$SWAPFILE" 2>/dev/null || echo "?")
  if [ "$size" != "$SWAP_BYTES" ]; then
    st WARNING "$SWAPFILE is $size bytes, config wants $SWAP_BYTES (not recreated automatically)"
  fi
  case "$label" in
    *:swapfile_t:*) st ok "$SWAPFILE ($((size / 1024 / 1024 / 1024)) GiB, swapfile_t)" ;;
    *)
      drift=1
      if [ "$mode" = apply ]; then restorecon -R "$SWAP_SUBVOL"; st relabeled "$SWAPFILE"
      else st mislabeled "$SWAPFILE ($label)"; fi
      ;;
  esac
else
  drift=1
  if [ "$mode" = apply ]; then
    if [ -e "$SWAP_SUBVOL" ] && [ "$subvol_ok" -eq 0 ]; then
      echo "ERROR: $SWAP_SUBVOL exists but is not a btrfs subvolume" >&2; exit 1
    fi
    [ "$subvol_ok" -eq 1 ] || btrfs subvolume create "$SWAP_SUBVOL"
    if [ "$fc_ok" -eq 0 ]; then
      semanage fcontext -a -t swapfile_t "$SWAP_SUBVOL(/.*)?" 2>/dev/null \
        || semanage fcontext -m -t swapfile_t "$SWAP_SUBVOL(/.*)?"
    fi
    [ -e "$SWAPFILE" ] || btrfs filesystem mkswapfile --size "$SWAP_SIZE" "$SWAPFILE"
    restorecon -R "$SWAP_SUBVOL"
    st created "$SWAPFILE ($SWAP_SIZE, $(stat -c %C "$SWAPFILE"))"
  else
    st missing "$SWAPFILE (subvolume=$subvol_ok selinux-rule=$fc_ok)"
  fi
fi

if [ "$mode" = apply ] && [ "$reload_systemd" -eq 1 ]; then systemctl daemon-reload; fi

say "Units:"
for u in "${ENABLE_UNITS[@]}"; do
  s=$(systemctl is-enabled "$u" 2>/dev/null || true)
  if [ "$s" = enabled ]; then st ok "$u enabled"
  else
    drift=1
    if [ "$mode" = apply ]; then systemctl enable --now "$u" >/dev/null 2>&1 || systemctl enable --now "$u"; st enabled "$u (was ${s:-unknown})"
    else st "${s:-unknown}" "$u (should be enabled)"; fi
  fi
done
for u in "${DISABLE_UNITS[@]}"; do
  s=$(systemctl is-enabled "$u" 2>/dev/null || true)
  case "$s" in
    disabled|masked|not-found|"") st ok "$u ${s:-absent}" ;;
    *)
      drift=1
      if [ "$mode" = apply ]; then systemctl disable --now "$u" >/dev/null 2>&1; st disabled "$u (was $s)"
      else st "$s" "$u (should be disabled)"; fi
      ;;
  esac
done

say "Kernel arguments:"
cur=" $(rpm-ostree kargs) "
if [ "$is_root" -eq 1 ] && [ -e "$SWAPFILE" ]; then
  offset=$(btrfs inspect-internal map-swapfile -r "$SWAPFILE")
  want=("resume=UUID=$FS_UUID" "resume_offset=$offset")
  if [[ "$cur" == *" ${want[0]} "* && "$cur" == *" ${want[1]} "* ]]; then
    st ok "${want[*]}"
  else
    drift=1
    if [ "$mode" = apply ]; then
      args=()
      for k in $cur; do
        case "$k" in resume=*|resume_offset=*) args+=("--delete=$k") ;; esac
      done
      args+=("--append=${want[0]}" "--append=${want[1]}")
      rpm-ostree kargs "${args[@]}" >/dev/null
      reboot_needed=1
      st set "${want[*]} (reboot required)"
    else
      st differs "want ${want[*]}"
    fi
  fi
else
  # Without root the swap file's offset cannot be read; check presence only.
  if [[ "$cur" == *" resume=UUID=$FS_UUID "* && "$cur" == *" resume_offset="* ]]; then
    st ok "resume=UUID=$FS_UUID resume_offset=… (exact offset needs root to verify)"
  else
    drift=1; st missing "resume=UUID=$FS_UUID resume_offset=<offset>"
  fi
fi
if [[ " $(cat /proc/cmdline) " != *" resume=UUID=$FS_UUID "* ]] && [[ "$cur" == *" resume=UUID=$FS_UUID "* ]]; then
  reboot_needed=1
fi

say "Battery charge thresholds:"
B=/sys/class/power_supply/BAT0
if [ -r "$B/charge_control_start_threshold" ] && [ -r "$B/charge_control_end_threshold" ]; then
  thr="$(cat "$B/charge_control_start_threshold")/$(cat "$B/charge_control_end_threshold")"
  if [ "$thr" = "$CHARGE_START/$CHARGE_END" ]; then
    st ok "start/end $thr"
  else
    drift=1
    if [ "$mode" = apply ]; then
      # Kernel requires start < end: raise end first, then set start.
      echo "$CHARGE_END" >"$B/charge_control_end_threshold"
      echo "$CHARGE_START" >"$B/charge_control_start_threshold"
      st set "start/end $CHARGE_START/$CHARGE_END (was $thr)"
    else
      st differs "start/end $thr, want $CHARGE_START/$CHARGE_END"
    fi
  fi
else
  st missing "$B/charge_control_*_threshold (thinkpad_acpi changed?)"
fi

if [ "$mode" = apply ]; then
  if [ "$reload_udev" -eq 1 ]; then
    udevadm control --reload
    say "note: udev rules reloaded; they apply to already-present devices at next boot"
  fi
  if [ "$restart_tuned" -eq 1 ]; then systemctl restart tuned tuned-ppd; say "note: tuned restarted"; fi
fi

# --- dependencies -------------------------------------------------------------
# Read-only checks that things these configs rely on still exist after an OS
# upgrade. Never changes anything; a failure makes --check exit 1 so `hms` warns.
say "Dependencies:"
dep_fail=0
dok() { st ok "$1"; }
dbad() { dep_fail=1; st BROKEN "$1"; }
dskip() { st skipped "$1"; }

# Suspend drop-in replaces exactly this ExecStart; if upstream changes it,
# then-hibernate.conf must be reviewed or suspend may break.
if [ -x /usr/lib/systemd/systemd-sleep ] &&
  grep -qx 'ExecStart=/usr/lib/systemd/systemd-sleep suspend' /usr/lib/systemd/system/systemd-suspend.service 2>/dev/null; then
  dok "systemd-suspend.service still runs 'systemd-sleep suspend'"
else
  dbad "systemd-suspend.service or systemd-sleep changed upstream: review systemd-suspend.service.d/then-hibernate.conf"
fi

sd_ver=$(systemctl --version | awk 'NR==1 {print $2}')
if [ "${sd_ver%%.*}" -ge 257 ] 2>/dev/null; then
  dok "systemd $sd_ver (HibernateOnACPower needs >= 257)"
else
  dbad "systemd $sd_ver is older than 257: HibernateOnACPower unsupported"
fi

if grep -q '\[none\]' /sys/kernel/security/lockdown 2>/dev/null; then
  dok "kernel lockdown none (Secure Boot off; hibernation allowed)"
else
  dbad "kernel lockdown is $(cat /sys/kernel/security/lockdown 2>/dev/null): hibernation is blocked (Secure Boot enabled?)"
fi

initrd=/usr/lib/modules/$(uname -r)/initramfs.img
if [ -r "$initrd" ]; then
  # Capture first: `lsinitrd | grep -q` fails under pipefail (SIGPIPE).
  initrd_list=$(lsinitrd "$initrd" 2>/dev/null || true)
  if grep -q 'systemd-hibernate-resume' <<<"$initrd_list"; then
    dok "initramfs for $(uname -r) contains systemd-hibernate-resume"
  else
    dbad "initramfs for $(uname -r) lacks systemd-hibernate-resume: resume from hibernation will fail"
  fi
else
  dskip "initramfs $initrd not readable"
fi

if [ -e "$SWAPFILE" ]; then
  ch=$(busctl call org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager CanHibernate 2>/dev/null || true)
  if [ "$ch" = 's "yes"' ]; then dok "logind CanHibernate = yes"
  else dbad "logind CanHibernate = ${ch:-error} (check: sudo ausearch -m avc -ts recent)"; fi
else
  dskip "CanHibernate (no swap file yet)"
fi

for p in "${TUNED_PROFILES[@]}"; do
  if [ -f "/usr/lib/tuned/profiles/$p/tuned.conf" ] || [ -f "/etc/tuned/profiles/$p/tuned.conf" ]; then
    dok "tuned profile $p"
  else
    dbad "tuned profile $p no longer exists (referenced by ppd.conf / performance-on-battery)"
  fi
done
if [ "$(systemctl is-active tuned-ppd 2>/dev/null)" = active ]; then dok "tuned-ppd running"
else dbad "tuned-ppd not running (ppd.conf may be invalid after a tuned upgrade: journalctl -u tuned-ppd)"; fi

missing_tools=()
for t in /usr/bin/cosmic-randr /usr/bin/gdbus /usr/bin/busctl; do [ -x "$t" ] || missing_tools+=("$t"); done
if [ "${#missing_tools[@]}" -gt 0 ]; then
  dbad "refresh-rate service tools missing: ${missing_tools[*]}"
elif [ "$is_root" -eq 0 ] && [ -n "${WAYLAND_DISPLAY:-}" ]; then
  kdl=$(timeout 5 /usr/bin/cosmic-randr list --kdl 2>/dev/null || true)
  block=$(awk -v o="\"$DISPLAY_OUTPUT\"" '$1 == "output" { inblk = ($2 == o) } inblk' <<<"$kdl")
  if [ -z "$block" ]; then
    dbad "cosmic-randr lists no output \"$DISPLAY_OUTPUT\" (output renamed or --kdl format changed)"
  elif ! grep -q 'enabled=#true' <<<"$block"; then
    dskip "cosmic-randr format ($DISPLAY_OUTPUT is disabled right now)"
  elif grep -Eq '^[[:space:]]*mode [0-9]+ [0-9]+ [0-9]+ current=#true' <<<"$block"; then
    dok "cosmic-randr --kdl format as expected for $DISPLAY_OUTPUT"
  else
    dbad "cosmic-randr --kdl mode format changed: refresh-rate-on-power will stop switching"
  fi
else
  dskip "cosmic-randr format (needs your Wayland session; run --check without sudo)"
fi

say ""
if [ "$drift" -eq 0 ]; then say "In sync."
elif [ "$mode" = check ]; then say "Drift found. Run 'pine-apply-system' to apply."
else say "Applied."
fi
[ "$dep_fail" -eq 1 ] && say "Dependency problems found (BROKEN above), likely from an OS upgrade."
[ "$reboot_needed" -eq 1 ] && say "Reboot needed for kernel arguments to take effect."

if [ "$mode" = check ] && { [ "$drift" -eq 1 ] || [ "$dep_fail" -eq 1 ]; }; then exit 1; fi
exit 0
