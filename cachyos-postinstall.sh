#!/usr/bin/env bash
# =============================================================================
#  cachyos-postinstall.sh
#  Post-install setup for CachyOS with the GNOME desktop
#
#  Copyright (C) 2026 colinsellens
#  SPDX-License-Identifier: GPL-3.0-or-later
#  This program is free software: you can redistribute it and/or modify it under
#  the terms of the GNU General Public License as published by the Free Software
#  Foundation, either version 3 of the License, or (at your option) any later
#  version. It comes with ABSOLUTELY NO WARRANTY. See the LICENSE file.
#
#   1) Full system update (pacman, plus AUR packages via paru)
#   2) Media codecs (GStreamer plugins, VA-API, DVD, archive formats)
#   3) Other drivers & firmware (Broadcom Wi-Fi, audio firmware)
#   4) Build tools (base-devel, headers for every installed kernel)
#   Extras:
#   5) Btrfs snapshots: snapper, snapshot on every pacman run (snap-pac),
#      bootable snapshots via limine-snapper-sync or grub-btrfs
#   6) Flathub
#   7) Firmware updates via fwupd
#   8) GNOME tweaks: min/max buttons, AppIndicator, Dash to Dock, Extension Manager,
#      Accent Color Everywhere (bundled in extensions/ in this repo), plus the
#      extensions.gnome.org extensions listed in GNOME_EXTENSIONS, the desktop
#      background, custom keyboard shortcuts and the GNOME_SETTINGS table
#   9) Microsoft core fonts (extracted from the original corefonts packages)
#  10) OpenSSL 3 compatibility libraries (only if the system no longer has them)
#   A) All of the above - snapshot first, firmware last
#   S) Software submenu: Brave Origin, qBittorrent, VLC, Bitwarden, Mullvad VPN,
#      VS Code, Claude Code, Extension Manager
#      (CachyOS/Arch repos first, then the AUR via paru, then Flathub)
#
#  Left to CachyOS on purpose (it already does these, and doing them again here
#  could break the install): kernels, the NVIDIA driver (chwd), CachyOS repos and
#  mirrors, Mesa/Vulkan drivers, gaming packages, Secure Boot.
#
#  Unattended: the steps don't stop to ask questions. Every choice is a setting
#  in the SETTINGS block below - edit it, or override one for a single run:
#      sudo OPT_BOOT_SNAPSHOTS=n ./cachyos-postinstall.sh 5
#  The menus show what is already installed, detected from the system.
#
#  Usage:  sudo ./cachyos-postinstall.sh        (interactive menu)
#          sudo ./cachyos-postinstall.sh A      (run everything)
#          sudo ./cachyos-postinstall.sh 2 5    (run selected steps)
#          sudo ./cachyos-postinstall.sh S      (go straight to the software menu)
# =============================================================================

set -uo pipefail

LOG="/var/log/cachyos-postinstall.log"

# GNOME extensions shipped in this repo under extensions/<uuid>/. If the script
# is run on its own (without the rest of the repo), they're fetched from GitHub.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd)"
REPO_TARBALL="https://github.com/colinsellens/cachyos-postinstall/archive/refs/heads/main.tar.gz"
REPO_RAW="https://raw.githubusercontent.com/colinsellens/cachyos-postinstall/main"
ACCENT_UUID="accent-color-everywhere@framagit.org"

# =============================================================================
#  SETTINGS  - y/n answers to everything the script would otherwise ask.
#  Edit here, or override per run:  sudo OPT_DASH_TO_DOCK=n ./cachyos-postinstall.sh 8
# =============================================================================
OPT_AUR="${OPT_AUR:-y}"                                 # allow AUR packages (built with paru as your user)
OPT_AUR_UPDATE="${OPT_AUR_UPDATE:-y}"                   #  1: also update AUR packages
OPT_BROADCOM_WL="${OPT_BROADCOM_WL:-n}"                 #  3: proprietary broadcom-wl Wi-Fi driver (only if a Broadcom chip is found)
OPT_BOOT_SNAPSHOTS="${OPT_BOOT_SNAPSHOTS:-y}"           #  5: boot snapshots from the boot menu (Limine or GRUB)
OPT_APPLY_FIRMWARE="${OPT_APPLY_FIRMWARE:-y}"           #  7: apply firmware updates (n = only list them)
OPT_ACCENT_COLOR="${OPT_ACCENT_COLOR:-y}"               #  8: bundled Accent Color Everywhere extension
OPT_APPINDICATOR="${OPT_APPINDICATOR:-y}"               #  8: tray icons (AppIndicator extension)
OPT_DASH_TO_DOCK="${OPT_DASH_TO_DOCK:-y}"               #  8: Dash to Dock
OPT_MSFONTS_EULA="${OPT_MSFONTS_EULA:-y}"               #  9: y = you accept https://corefonts.sourceforge.net/eula.htm
OPT_BRAVE_LOCK_BITWARDEN="${OPT_BRAVE_LOCK_BITWARDEN:-n}"       # S: force-install Bitwarden in Brave (can't be switched off)
OPT_BRAVE_FLATHUB_FALLBACK="${OPT_BRAVE_FLATHUB_FALLBACK:-n}"   # S: if Brave Origin fails, install regular Brave from Flathub
OPT_REBOOT_WHEN_DONE="${OPT_REBOOT_WHEN_DONE:-y}"       # reboot automatically at the end if a step needs it

# Extensions from extensions.gnome.org installed by step 8:  "ID | name"
# ID is the number in the extension's URL: extensions.gnome.org/extension/<ID>/…
# The build matching this GNOME Shell version is downloaded; delete a line to drop one.
GNOME_EXTENSIONS=(
  "19|User Themes"
  "517|Caffeine"
  "1319|GSConnect"
  "779|Clipboard Indicator"
  "2087|Desktop Icons NG (DING)"
  "3960|Transparent Top Bar (Adjustable transparency)"
)
EGO_STATE="/var/lib/cachyos-postinstall/ego-extensions"   # "ID uuid" for each one installed

# Used only if the Arch packages for these two can't be installed
EGO_APPINDICATOR_ID=615
EGO_DASH_TO_DOCK_ID=307

# Desktop background set by step 8: an image kept in this repo (empty = leave the background alone)
WALLPAPER="${WALLPAPER-wallpapers/forest-fog.jpg}"

# Custom keyboard shortcuts added by step 8:  "name | command | key combination"
CUSTOM_SHORTCUTS=(
  "Resources|gnome-system-monitor|<Control><Alt>Delete"
)

# GNOME settings applied by step 8, one per line:  "schema key value"
# Schemas of installed extensions work too (looked up in the extension's folder).
GNOME_SETTINGS=(
  "org.gnome.desktop.wm.preferences button-layout 'appmenu:minimize,maximize,close'"
  "org.gnome.desktop.peripherals.touchpad tap-to-click true"
  "org.gnome.desktop.peripherals.mouse speed 0.5"                                  # pointer speed 75% (range -1 … 1)
  "org.gnome.desktop.peripherals.touchpad speed 0.5"                               # same for the touchpad
  "org.gnome.desktop.interface color-scheme 'prefer-dark'"                         # dark style
  "org.gnome.desktop.session idle-delay 900"                                       # blank the screen after 15 minutes
  "org.gnome.settings-daemon.plugins.power sleep-inactive-ac-type 'nothing'"       # no automatic suspend when plugged in
  "org.gnome.settings-daemon.plugins.media-keys logout ['<Control><Alt>l']"        # log out: Ctrl+Alt+L (frees Ctrl+Alt+Del)
  "org.gnome.desktop.interface show-battery-percentage true"
  "org.gnome.desktop.interface clock-show-weekday true"
  "org.gnome.desktop.interface enable-hot-corners false"
  "org.gnome.settings-daemon.plugins.color night-light-enabled true"
  "org.gtk.gtk4.Settings.FileChooser sort-directories-first true"
  "org.gtk.Settings.FileChooser sort-directories-first true"
  # Accent Color Everywhere - uncomment and edit (the extension's defaults are shown):
  # "org.gnome.shell.extensions.accent-color-everywhere source 'wallpaper'"       # or 'custom' / 'system'
  # "org.gnome.shell.extensions.accent-color-everywhere custom-color '#3584e4'"   # used when source is 'custom'
  # "org.gnome.shell.extensions.accent-color-everywhere gnome-palette true"       # false = exact colour
  # "org.gnome.shell.extensions.accent-color-everywhere target-border true"       # focused-window outline
  # "org.gnome.shell.extensions.accent-color-everywhere border-width 1"
)

NEED_REBOOT=0
declare -A RESULT

# ---------- output helpers ---------------------------------------------------
if [[ -t 1 ]]; then
  C_B=$'\e[1m'; C_G=$'\e[32m'; C_Y=$'\e[33m'; C_R=$'\e[31m'; C_C=$'\e[36m'; C_D=$'\e[2m'; C_0=$'\e[0m'
else
  C_B=; C_G=; C_Y=; C_R=; C_C=; C_D=; C_0=
fi
info() { echo "${C_C}==>${C_0} $*"; echo "[INFO] $*" >>"$LOG"; }
ok()   { echo "${C_G} ✔${C_0}  $*"; echo "[ OK ] $*" >>"$LOG"; }
warn() { echo "${C_Y} !${C_0}  $*"; echo "[WARN] $*" >>"$LOG"; }
err()  { echo "${C_R} ✘${C_0}  $*"; echo "[FAIL] $*" >>"$LOG"; }

# Run a non-interactive command, show output and append it to the log
run() {
  echo "+ $*" >>"$LOG"
  "$@" 2>&1 | tee -a "$LOG"
  return "${PIPESTATUS[0]}"
}

# Read a y/n setting from the SETTINGS block instead of asking.
opt() {  # opt OPT_NAME "what it controls"  -> true when the setting is y
  local v="${!1:-n}"
  if [[ ${v,,} == y* ]]; then info "$2: yes  ($1)"; return 0; fi
  info "$2: no  (set $1=y to enable)"; return 1
}

have() { pacman -Q "$@" >/dev/null 2>&1; }   # true when every named package is installed

# pacman install. --needed skips what's already there; with --noconfirm pacman
# answers "no" to removing a conflicting package, so it fails rather than
# replacing anything CachyOS installed.
pac() { run pacman -S --needed --noconfirm "$@"; }

# Install a list of packages; if the batch fails, try them one at a time so a
# single missing package doesn't stop the rest.
pac_each() {
  pac "$@" && return 0
  warn "Installing them together failed - trying one at a time."
  local p rc=0
  for p in "$@"; do pac "$p" || { warn "$p could not be installed."; rc=1; }; done
  return $rc
}

# ---------- pre-flight -------------------------------------------------------
if [[ $EUID -ne 0 ]]; then
  exec sudo -E bash "$0" "$@"
fi
touch "$LOG"; chmod 600 "$LOG"
echo "===== $(date -Is) run started =====" >>"$LOG"

# shellcheck disable=SC1091
. /etc/os-release
if [[ ${ID:-} != cachyos ]]; then
  if [[ " ${ID_LIKE:-} " == *" arch "* || ${ID:-} == arch ]]; then
    warn "Written for CachyOS; this is ${PRETTY_NAME:-${ID:-unknown}}. Most steps should still work."
  else
    err "This is not CachyOS or another Arch-based system (ID=${ID:-unknown}). Aborting."; exit 1
  fi
fi
command -v lspci >/dev/null || pac pciutils >/dev/null

# ---------- helpers for running things as the desktop user -------------------
desktop_user() { [[ -n ${SUDO_USER:-} && ${SUDO_USER} != root ]] && echo "$SUDO_USER"; }
user_home() { local u; u="$(desktop_user)" || return 1; getent passwd "$u" | cut -d: -f6; }
extension_installed() {   # extension_installed UUID - for the desktop user or system-wide
  local home
  if home="$(user_home)" && [[ -f $home/.local/share/gnome-shell/extensions/$1/metadata.json ]]; then
    return 0
  fi
  [[ -f /usr/share/gnome-shell/extensions/$1/metadata.json ]]
}
ego_uuid() { awk -v id="$1" '$1==id {print $2; exit}' "$EGO_STATE" 2>/dev/null; }   # uuid recorded for an EGO ID
as_user() {   # run a command inside the desktop user's session (for gsettings etc.)
  local u uid; u="$(desktop_user)" || return 1; uid="$(id -u "$u")"
  sudo -u "$u" DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus" \
    XDG_RUNTIME_DIR="/run/user/$uid" "$@"
}
flathub_enabled() { flatpak remotes --columns=name 2>/dev/null | grep -qx flathub; }
gpu_lines() { lspci -nn | grep -Ei 'vga|3d controller|display controller'; }

# Header packages for every installed kernel (CachyOS often has more than one:
# linux-cachyos, linux-cachyos-lts…). Each kernel names its package in pkgbase.
kernel_header_pkgs() {
  local f
  for f in /usr/lib/modules/*/pkgbase; do [[ -f $f ]] && echo "$(<"$f")-headers"; done | sort -u
}

# ---------- AUR (paru) ---------------------------------------------------------
# paru refuses to run as root, so AUR packages are built as the desktop user.
# For the length of this run only, that user may run pacman through sudo without
# a password (so builds don't stall on a prompt); the rule is removed on exit.
AUR_SUDOERS="/etc/sudoers.d/90-cachyos-postinstall-aur"
cleanup_aur_sudoers() { rm -f "$AUR_SUDOERS"; }
trap cleanup_aur_sudoers EXIT
trap 'cleanup_aur_sudoers; exit 130' INT TERM

aur_ready() {
  [[ ${OPT_AUR,,} == y* ]] || { info "AUR disabled (OPT_AUR=n)."; return 1; }
  local u tmp; u="$(desktop_user)" || { warn "AUR packages need the script started via sudo from your own account."; return 1; }
  command -v paru >/dev/null || pac paru || { err "paru is not installed and couldn't be installed."; return 1; }
  if [[ ! -f $AUR_SUDOERS ]]; then
    tmp="$(mktemp)"
    printf 'Defaults:%s verifypw=any\n%s ALL=(root) NOPASSWD: /usr/bin/pacman\n' "$u" "$u" >"$tmp"
    if visudo -cf "$tmp" >/dev/null 2>&1; then
      install -m 0440 "$tmp" "$AUR_SUDOERS"
    else
      warn "Could not set up password-free pacman for paru - you may be asked for your password."
    fi
    rm -f "$tmp"
  fi
}

aur_install() {   # aur_install pkg...  (built as the desktop user)
  aur_ready || return 1
  local u; u="$(desktop_user)"
  info "Building from the AUR as $u: $*  (AUR packages are user-submitted - review them if unsure)"
  ( cd /tmp && run sudo -u "$u" -H paru -S --needed --noconfirm --skipreview "$@" )
}

# Repos first, AUR second.
pkg_install() {   # pkg_install pkg...
  pac "$@" && return 0
  warn "Not in the CachyOS/Arch repos (or failed) - trying the AUR: $*"
  aur_install "$@"
}

# ---------- STEP 1: update ---------------------------------------------------
step_update() {
  info "Upgrading the system (this can take a while)…"
  run pacman -Syu --noconfirm || return 1
  # Arch removes the running kernel's modules when it upgrades the kernel
  if [[ ! -d /usr/lib/modules/$(uname -r) ]]; then
    warn "The running kernel was upgraded - reboot when convenient."
    NEED_REBOOT=1
  fi
  if opt OPT_AUR_UPDATE "Update AUR packages too"; then
    if aur_ready; then
      ( cd /tmp && run sudo -u "$(desktop_user)" -H paru -Sua --noconfirm --skipreview ) \
        || warn "Some AUR updates failed (see $LOG)."
    fi
  fi
  ok "System updated."
}

# ---------- STEP 2: codecs ---------------------------------------------------
step_codecs() {
  local rc=0 gpus
  # Arch's ffmpeg is already the full build, so there is nothing to swap.
  info "Installing GStreamer plugins, DVD and archive-format support…"
  pac_each gst-plugins-base gst-plugins-good gst-plugins-bad gst-plugins-ugly gst-libav \
    libdvdcss libdvdread libdvdnav unrar 7zip cabextract lame libva-utils || rc=1

  info "Hardware video decode (VA-API) - detecting GPU…"
  gpus="$(gpu_lines)"; echo "$gpus" | sed 's/^/    /'
  if grep -qi intel <<<"$gpus"; then
    pac intel-media-driver || warn "intel-media-driver failed"
    pac libva-intel-driver || true     # pre-Broadwell iGPUs
  fi
  # AMD: VA-API comes with CachyOS's Mesa - nothing to add, and Mesa is left alone.
  if grep -qi nvidia <<<"$gpus" && have nvidia-utils; then
    pac libva-nvidia-driver || warn "libva-nvidia-driver failed"
  fi
  [[ $rc -eq 0 ]] && ok "Codecs installed. Check decode later with: vainfo"
  return $rc
}

# ---------- STEP 3: other drivers & firmware ---------------------------------
step_drivers() {
  local did=0 net
  net="$(lspci -nn | grep -i 'network controller')"

  if grep -qi broadcom <<<"$net"; then
    did=1
    echo; echo "    Broadcom Wi-Fi detected:"; grep -i broadcom <<<"$net" | sed 's/^/      /'
    echo "    Only BCM43xx chips unsupported by brcmfmac/b43 need the 'wl' driver."
    if opt OPT_BROADCOM_WL "Proprietary broadcom-wl driver (DKMS)"; then
      # shellcheck disable=SC2046
      pac_each $(kernel_header_pkgs) || true
      pac broadcom-wl-dkms || return 1
      NEED_REBOOT=1
    fi
  fi

  info "Installing extra firmware…"
  pac_each linux-firmware sof-firmware alsa-firmware alsa-ucm-conf || true

  [[ $did -eq 0 ]] && info "No Broadcom Wi-Fi needing the proprietary driver found."
  ok "Driver/firmware step complete."
}

# ---------- STEP 4: build tools ---------------------------------------------
step_devtools() {
  local hdrs
  mapfile -t hdrs < <(kernel_header_pkgs)
  info "Installing base-devel, git and headers for: ${hdrs[*]:-no kernels found}…"
  pac base-devel git || return 1
  [[ ${#hdrs[@]} -gt 0 ]] && { pac_each "${hdrs[@]}" || warn "Some kernel headers could not be installed."; }
  if [[ -d /usr/lib/modules/$(uname -r)/build ]]; then
    ok "Build tools ready for kernel $(uname -r)."
  else
    warn "No build tree for the running kernel - reboot into the newest kernel."
  fi
}

# ---------- STEP 5: Btrfs snapshots ------------------------------------------
bootloader() {   # prints limine | grub | other
  if have limine || [[ -f /boot/limine.conf || -f /boot/limine/limine.conf ]]; then echo limine
  elif have grub && [[ -f /boot/grub/grub.cfg ]]; then echo grub
  else echo other; fi
}

step_snapshots() {
  local u
  if [[ $(findmnt -n -o FSTYPE /) != btrfs ]]; then
    warn "Root filesystem is not Btrfs - snapshots skipped."; return 2
  fi
  info "Installing snapper and snap-pac (snapshot before and after every pacman run)…"
  pac snapper snap-pac || return 1
  pkg_install btrfs-assistant || warn "btrfs-assistant (GUI for browsing/restoring snapshots) not installed"

  if snapper -c root get-config >/dev/null 2>&1; then
    ok "Snapper config for / already exists (kept as CachyOS set it up)."
  elif [[ -e /.snapshots ]]; then
    # The installer made its own /.snapshots subvolume; creating a config over it
    # means unmounting and re-creating subvolumes, which this script won't do.
    err "/.snapshots already exists but snapper has no 'root' config."
    echo "    Set it up with btrfs-assistant or see https://wiki.archlinux.org/title/Snapper"; return 1
  else
    run snapper -c root create-config / || return 1
    # Snapshots on pacman runs only - no hourly timeline eating disk space
    run snapper -c root set-config TIMELINE_CREATE=no NUMBER_LIMIT=10 NUMBER_LIMIT_IMPORTANT=5 || true
  fi
  if u="$(desktop_user)"; then
    run snapper -c root set-config "ALLOW_USERS=$u" SYNC_ACL=yes || true
  fi
  run systemctl enable --now snapper-cleanup.timer || true
  ok "pacman will snapshot / around every transaction (snap-pac)."

  run snapper -c root create -c important -d "baseline before cachyos-postinstall" \
    && ok "Baseline snapshot taken."

  if opt OPT_BOOT_SNAPSHOTS "Boot snapshots from the boot menu"; then
    case "$(bootloader)" in
      limine)
        info "Limine detected - adding snapshot entries with limine-snapper-sync…"
        pkg_install limine-snapper-sync || return 1
        run systemctl enable --now limine-snapper-sync.service || warn "limine-snapper-sync service not started"
        ok "Snapshots will appear in the Limine menu." ;;
      grub)
        info "GRUB detected - adding a snapshots submenu with grub-btrfs…"
        pac grub-btrfs inotify-tools || return 1
        run grub-mkconfig -o /boot/grub/grub.cfg || warn "grub-mkconfig reported errors"
        run systemctl enable --now grub-btrfsd || warn "grub-btrfsd service not started"
        ok "grub-btrfs installed." ;;
      *)
        warn "systemd-boot / rEFInd can't boot Btrfs snapshots - restore them with btrfs-assistant instead." ;;
    esac
  fi
}

# ---------- STEP 6: Flathub --------------------------------------------------
step_flathub() {
  pac flatpak || return 1
  run flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo || return 1
  run flatpak remote-modify --enable flathub || true
  flathub_enabled && ok "Flathub enabled ($(flatpak remote-ls flathub --app --columns=application 2>/dev/null | wc -l) apps visible)."
}

# ---------- STEP 7: firmware -------------------------------------------------
step_firmware() {
  pac fwupd || return 1
  run fwupdmgr refresh --force || warn "Could not refresh LVFS metadata"
  echo
  local out; out="$(fwupdmgr get-updates 2>&1)"; echo "$out" | sed 's/^/    /'; echo "$out" >>"$LOG"
  if grep -Eqi 'no updat|no upgrades|no updatable' <<<"$out"; then
    ok "Firmware is up to date."; return 0
  fi
  if grep -qi discharging /sys/class/power_supply/BAT*/status 2>/dev/null; then
    warn "Running on battery - many firmware updates are refused. Plug into AC first."
  fi
  if opt OPT_APPLY_FIRMWARE "Apply the firmware updates listed above"; then
    fwupdmgr update -y --no-reboot-check || { err "fwupdmgr update failed"; return 1; }
    NEED_REBOOT=1
  else
    return 2
  fi
}

# ---------- STEP 8: GNOME tweaks --------------------------------------------
add_extension() {   # enable a GNOME extension for the desktop user (takes effect at next login)
  local uuid=$1 cur
  cur="$(as_user gsettings get org.gnome.shell enabled-extensions 2>/dev/null)" || return 1
  grep -q "'$uuid'" <<<"$cur" && return 0
  if [[ $cur == "@as []" || $cur == "[]" ]]; then cur="['$uuid']"; else cur="${cur%]}, '$uuid']"; fi
  as_user gsettings set org.gnome.shell enabled-extensions "$cur"
}

# Copy an unpacked extension (folder SRC containing metadata.json) into place
# for the desktop user, or system-wide if the script wasn't started via sudo.
deploy_extension() {   # deploy_extension UUID SRC
  local uuid=$1 src=$2 dest u home
  if u="$(desktop_user)"; then
    home="$(getent passwd "$u" | cut -d: -f6)"
    dest="$home/.local/share/gnome-shell/extensions/$uuid"
  else
    u=""; dest="/usr/share/gnome-shell/extensions/$uuid"
  fi

  if [[ -e $dest/.git ]]; then
    # A git checkout there is a working copy - never overwrite it
    warn "$dest is a git checkout - leaving it untouched."; return 0
  fi
  if [[ -n $u ]]; then
    sudo -u "$u" mkdir -p "$dest" || { err "Could not create $dest"; return 1; }
  else
    install -d "$dest"
  fi
  find "$dest" -mindepth 1 -delete            # clear any previous copy
  cp -r --preserve=mode,timestamps "$src/." "$dest/" || { err "Copy to $dest failed"; return 1; }
  if [[ -d $dest/schemas ]] && command -v glib-compile-schemas >/dev/null; then
    glib-compile-schemas "$dest/schemas" >>"$LOG" 2>&1 || warn "Could not recompile the extension's settings schema"
  fi
  [[ -n $u ]] && chown -R "$u:" "$dest"
  ok "Installed $uuid to $dest."
}

# Install one extension from extensions.gnome.org by the number in its URL.
install_ego_extension() {   # install_ego_extension ID "Name"
  local id=$1 name=$2 shellver json uuid url tmp rc=0
  uuid="$(ego_uuid "$id")"
  if [[ -n $uuid ]] && extension_installed "$uuid"; then
    ok "$name already installed."; EXT_ADD+=("$uuid"); return 0
  fi
  shellver="$(gnome-shell --version 2>/dev/null | grep -oE '[0-9]+' | head -1)"
  [[ -n $shellver ]] || { err "Can't tell the GNOME Shell version - is gnome-shell installed?"; return 1; }
  command -v curl >/dev/null && command -v unzip >/dev/null || pac curl unzip || return 1

  info "$name: looking up the build for GNOME Shell $shellver…"
  json="$(curl -fsSL --retry 2 "https://extensions.gnome.org/extension-info/?pk=$id&shell_version=$shellver" 2>>"$LOG")" \
    || { warn "$name: extensions.gnome.org has no build for GNOME Shell $shellver (or can't be reached)."; return 1; }
  uuid="$(grep -oE '"uuid": *"[^"]+"' <<<"$json" | head -1 | cut -d'"' -f4)"
  url="$(grep -oE '"download_url": *"[^"]+"' <<<"$json" | head -1 | cut -d'"' -f4)"; url="${url//\\/}"
  if [[ ! $uuid =~ ^[A-Za-z0-9._-]+@[A-Za-z0-9._-]+$ || $url != /download-extension/* ]]; then
    err "$name: unexpected answer from extensions.gnome.org for ID $id."; return 1
  fi

  tmp="$(mktemp -d)"
  if curl -fsSL --retry 2 -o "$tmp/ext.zip" "https://extensions.gnome.org$url" 2>>"$LOG" \
     && unzip -q -o "$tmp/ext.zip" -d "$tmp/ext" >>"$LOG" 2>&1 \
     && grep -qF "\"$uuid\"" "$tmp/ext/metadata.json" 2>/dev/null; then
    deploy_extension "$uuid" "$tmp/ext" || rc=1
  else
    err "$name: download or unpack failed."; rc=1
  fi
  rm -rf "$tmp"
  [[ $rc -eq 0 ]] || return 1

  install -d "$(dirname "$EGO_STATE")"
  { grep -v "^$id " "$EGO_STATE" 2>/dev/null; echo "$id $uuid"; } >"$EGO_STATE.new" && mv "$EGO_STATE.new" "$EGO_STATE"
  EXT_ADD+=("$uuid")
}

# An extension packaged for Arch, with extensions.gnome.org as the fallback.
install_packaged_extension() {   # install_packaged_extension pkg uuid EGO_ID "Name"
  local pkg=$1 uuid=$2 id=$3 name=$4
  if pac "$pkg"; then EXT_ADD+=("$uuid"); return 0; fi
  warn "$name: package $pkg not available - using extensions.gnome.org instead."
  install_ego_extension "$id" "$name"
}

# Install a GNOME extension bundled in this repo (extensions/<uuid>/).
install_bundled_extension() {
  local uuid=$1 src="$SCRIPT_DIR/extensions/$1" tmp="" shellver rc=0

  if [[ ! -f $src/metadata.json ]]; then
    info "extensions/$uuid is not next to this script - fetching it from GitHub…"
    command -v curl >/dev/null && command -v tar >/dev/null || pac curl tar || return 1
    tmp="$(mktemp -d)"
    if ! curl -fsSL --retry 3 "$REPO_TARBALL" \
         | tar -xz -C "$tmp" --strip-components=1 --wildcards "*/extensions/$uuid/*" 2>>"$LOG"; then
      err "Could not download $uuid from $REPO_TARBALL"; rm -rf "$tmp"; return 1
    fi
    src="$tmp/extensions/$uuid"
  fi
  if ! grep -q "\"uuid\": *\"$uuid\"" "$src/metadata.json" 2>/dev/null; then
    err "$src does not look like the $uuid extension."; [[ -n $tmp ]] && rm -rf "$tmp"; return 1
  fi

  # Warn (don't block) if this GNOME Shell version isn't one the extension declares
  shellver="$(gnome-shell --version 2>/dev/null | grep -oE '[0-9]+' | head -1)"
  if [[ -n $shellver ]] && ! grep -q "\"$shellver\"" "$src/metadata.json"; then
    warn "$uuid doesn't list GNOME Shell $shellver as supported - it may refuse to load."
  fi

  deploy_extension "$uuid" "$src" || rc=1
  [[ -n $tmp ]] && rm -rf "$tmp"
  return $rc
}

# Copy the WALLPAPER image from this repo into the user's backgrounds folder and set it.
install_wallpaper() {
  [[ -n $WALLPAPER ]] || return 0
  local src="$SCRIPT_DIR/$WALLPAPER" name="${WALLPAPER##*/}" u home dest tmp="" rc=0
  u="$(desktop_user)" && home="$(user_home)" || return 1
  if [[ ! -f $src ]]; then
    info "$WALLPAPER is not next to this script - fetching it from GitHub…"
    tmp="$(mktemp -d)"; src="$tmp/$name"
    curl -fsSL --retry 3 -o "$src" "$REPO_RAW/$WALLPAPER" 2>>"$LOG" \
      || { warn "Could not download the wallpaper - background left unchanged."; rm -rf "$tmp"; return 1; }
  fi
  dest="$home/.local/share/backgrounds/$name"
  if sudo -u "$u" mkdir -p "${dest%/*}" && install -m 0644 -o "$u" -g "$(id -gn "$u")" "$src" "$dest"; then
    if as_user gsettings set org.gnome.desktop.background picture-uri "'file://$dest'" >>"$LOG" 2>&1 \
       && as_user gsettings set org.gnome.desktop.background picture-uri-dark "'file://$dest'" >>"$LOG" 2>&1 \
       && as_user gsettings set org.gnome.desktop.background picture-options "'zoom'" >>"$LOG" 2>&1; then
      ok "Desktop background set to $dest."
    else
      warn "Wallpaper copied to $dest but could not be set (not in a GNOME session?)."; rc=1
    fi
  else
    warn "Could not copy the wallpaper to $dest."; rc=1
  fi
  [[ -n $tmp ]] && rm -rf "$tmp"
  return $rc
}

# Package that owns /usr/bin/<exe>, from pacman's file database
pkg_for_command() {
  [[ -n ${PACMAN_FILES_SYNCED:-} ]] || { pacman -Fy >>"$LOG" 2>&1; PACMAN_FILES_SYNCED=1; }
  pacman -Fq "/usr/bin/$1" 2>/dev/null | head -1 | sed 's|.*/||'
}

# Add the CUSTOM_SHORTCUTS table to GNOME's custom keyboard shortcuts.
# A shortcut with the same name is updated in place; others are left alone.
apply_custom_shortcuts() {
  local schema=org.gnome.settings-daemon.plugins.media-keys
  local base=/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings
  local row name cmd binding exe pkg list p path i
  for row in "${CUSTOM_SHORTCUTS[@]}"; do
    IFS='|' read -r name cmd binding <<<"$row"
    [[ -n $name && -n $cmd && -n $binding ]] || { warn "Ignoring malformed shortcut: $row"; continue; }
    exe="${cmd%% *}"
    if ! command -v "$exe" >/dev/null; then
      pkg="$(pkg_for_command "$exe")"
      { [[ -n $pkg ]] && pac "$pkg"; } \
        || warn "'$exe' is not installed - the '$name' shortcut won't do anything until it is."
    fi
    list="$(as_user gsettings get "$schema" custom-keybindings 2>/dev/null)" \
      || { warn "Could not read the keyboard shortcuts (not in a GNOME session?)."; return 1; }
    path=""
    for p in $(grep -oE "$base/[^']+/" <<<"$list"); do
      if [[ "$(as_user gsettings get "$schema.custom-keybinding:$p" name 2>/dev/null)" == "'$name'" ]]; then path=$p; break; fi
    done
    if [[ -z $path ]]; then
      i=0; while grep -qF "$base/custom$i/" <<<"$list"; do i=$((i+1)); done
      path="$base/custom$i/"
      if [[ $list == "@as []" || $list == "[]" ]]; then list="['$path']"; else list="${list%]}, '$path']"; fi
      as_user gsettings set "$schema" custom-keybindings "$list" >>"$LOG" 2>&1 \
        || { warn "Could not add the '$name' shortcut."; continue; }
    fi
    if as_user gsettings set "$schema.custom-keybinding:$path" name "'$name'" >>"$LOG" 2>&1 \
       && as_user gsettings set "$schema.custom-keybinding:$path" command "'$cmd'" >>"$LOG" 2>&1 \
       && as_user gsettings set "$schema.custom-keybinding:$path" binding "'$binding'" >>"$LOG" 2>&1; then
      ok "Shortcut '$name': $binding runs '$cmd'."
    else
      warn "Could not set the '$name' shortcut."
    fi
  done
}

# Apply the GNOME_SETTINGS table for the desktop user.
apply_gnome_settings() {
  local line schema key value file home n=0 bad=0
  local -a args
  home="$(user_home)" || return 1
  for line in "${GNOME_SETTINGS[@]}"; do
    read -r schema key value <<<"$line"
    [[ -n $schema && -n $key && -n $value ]] || { warn "Ignoring malformed GNOME setting: $line"; continue; }
    args=()
    if [[ $schema == org.gnome.shell.extensions.* ]]; then
      # Extension schemas live in the extension's own folder, not the system one
      file="$(compgen -G "$home/.local/share/gnome-shell/extensions/*/schemas/$schema.gschema.xml" | head -1)"
      [[ -n $file ]] || file="$(compgen -G "/usr/share/gnome-shell/extensions/*/schemas/$schema.gschema.xml" | head -1)"
      [[ -n $file ]] && args=(--schemadir "${file%/*}")
    fi
    if as_user gsettings "${args[@]}" set "$schema" "$key" "$value" >>"$LOG" 2>&1; then
      n=$((n+1))
    else
      warn "Could not set $schema $key"; bad=$((bad+1))
    fi
  done
  if [[ $bad -eq 0 ]]; then ok "Applied $n GNOME settings."
  else warn "Applied $n GNOME settings, $bad failed (not in a GNOME session, or a key doesn't exist on this version)."; fi
}

step_gnome() {
  command -v gnome-shell >/dev/null || { warn "GNOME Shell is not installed - this step is for the GNOME edition."; return 2; }
  pac gnome-tweaks || return 1

  echo "    Accent Color Everywhere applies one accent colour (from the wallpaper, a"
  echo "    colour you pick, or GNOME Settings) to the Shell, GTK 3/4, Qt apps and icons."
  if opt OPT_ACCENT_COLOR "Bundled Accent Color Everywhere extension"; then
    install_bundled_extension "$ACCENT_UUID" && EXT_ADD+=("$ACCENT_UUID")
  fi

  if opt OPT_APPINDICATOR "AppIndicator support (tray icons for Discord, Nextcloud, Steam…)"; then
    install_packaged_extension gnome-shell-extension-appindicator appindicatorsupport@rgcjonas.gmail.com \
      "$EGO_APPINDICATOR_ID" "AppIndicator" || warn "AppIndicator was not installed."
  fi
  if opt OPT_DASH_TO_DOCK "Dash to Dock (always-visible dock)"; then
    install_packaged_extension gnome-shell-extension-dash-to-dock dash-to-dock@micxgx.gmail.com \
      "$EGO_DASH_TO_DOCK_ID" "Dash to Dock" || warn "Dash to Dock was not installed."
  fi
  local row id name
  for row in "${GNOME_EXTENSIONS[@]}"; do
    IFS='|' read -r id name <<<"$row"
    install_ego_extension "$id" "$name" || warn "$name was not installed."
  done

  sw_install "Extension Manager" "extension-manager" "" com.mattjakeman.ExtensionManager \
    || warn "Extension Manager not installed"

  if desktop_user >/dev/null; then
    apply_gnome_settings
    apply_custom_shortcuts
    install_wallpaper
    local e; for e in "${EXT_ADD[@]}"; do add_extension "$e" || warn "Could not enable $e"; done
    [[ ${#EXT_ADD[@]} -gt 0 ]] && info "Extensions enable at your next log-in (Wayland can't reload the shell)."
  else
    warn "Run the script via sudo from your desktop session to apply per-user GNOME settings."
  fi
  ok "GNOME tweaks done."
}
EXT_ADD=()

# ---------- STEP 9: Microsoft core fonts ------------------------------------
step_msfonts() {
  local dest=/usr/share/fonts/msttcore
  if [[ -f $dest/arial.ttf ]]; then ok "Microsoft core fonts already installed."; return 0; fi
  echo "    Installs Arial, Times New Roman, Verdana, Georgia, Courier New, Comic Sans,"
  echo "    Impact, Trebuchet, Andale Mono and Webdings from the original corefonts"
  echo "    packages on SourceForge. Fonts are extracted with cabextract; no third-party"
  echo "    package or install scripts are run. They are covered by Microsoft's EULA:"
  echo "    https://corefonts.sourceforge.net/eula.htm"
  opt OPT_MSFONTS_EULA "Microsoft core fonts EULA accepted" || return 2

  pac cabextract curl fontconfig || return 1
  local tmp f fail=0; tmp="$(mktemp -d)"
  for f in andale32 arial32 arialb32 comic32 courie32 georgi32 impact32 times32 trebuc32 verdan32 webdin32; do
    if curl -fsSL --retry 3 -o "$tmp/$f.exe" "https://downloads.sourceforge.net/corefonts/$f.exe"; then
      cabextract -q -L -F '*.ttf' -d "$tmp/ttf" "$tmp/$f.exe" >>"$LOG" 2>&1 || fail=1
    else
      warn "Download failed: $f.exe"; fail=1
    fi
  done
  if compgen -G "$tmp/ttf/*.ttf" >/dev/null; then
    install -d "$dest" && install -m 0644 "$tmp"/ttf/*.ttf "$dest/"
    fc-cache -f "$dest" >>"$LOG" 2>&1
    ok "Installed $(find "$dest" -name '*.ttf' | wc -l) font files to $dest."
  else
    err "No fonts extracted."; fail=1
  fi
  rm -rf "$tmp"
  return $fail
}

# ---------- STEP 10: OpenSSL 3 compat ---------------------------------------
# Vendor binaries (VS Code's extension signer, older proprietary apps) link
# libssl.so.3. While Arch's own openssl is 3.x this is already there and the
# step does nothing; once Arch moves to OpenSSL 4 it adds the compat package.
step_openssl3() {
  if [[ -e /usr/lib/libssl.so.3 ]]; then
    ok "libssl.so.3 is already provided ($(pacman -Qoq /usr/lib/libssl.so.3 2>/dev/null)) - nothing to do."; return 0
  fi
  pkg_install openssl-3 || return 1
  ok "OpenSSL 3 compatibility libraries installed."
}

# =============================================================================
#  SOFTWARE SUBMENU  (S)
#  Rule: CachyOS/Arch repos first, then the AUR, then Flathub.
# =============================================================================
declare -A SW_RESULT

# One line per app:   key | menu label | repo package(s) | AUR package(s) | Flathub app ID
#   Tried in that order; leave any field empty to skip it.
#   To add an ordinary app, add a line - nothing else is needed.
#   Optional hooks, picked up by name when they exist:
#     sw_pre_<key>       runs first; non-zero = skip the repo and AUR attempts
#     sw_post_<key>      runs after a successful install
#     sw_fallback_<key>  runs if nothing else worked
#     sw_status_<key>    extra "is it installed?" check for the menu
SOFTWARE=(
  "brave|Brave Origin + Bitwarden extension (policy)||brave-origin-bin|"
  "qbittorrent|qBittorrent|qbittorrent||org.qbittorrent.qBittorrent"
  "vlc|VLC media player|vlc||org.videolan.VLC"
  "bitwarden|Bitwarden|bitwarden||com.bitwarden.desktop"
  "mullvad|Mullvad VPN (AUR)||mullvad-vpn-bin|"
  "vscode|VS Code (Microsoft build, AUR)||visual-studio-code-bin|com.visualstudio.code"
  "claude_code|Claude Code (AUR)||claude-code|"
  "extmanager|Extension Manager|extension-manager||com.mattjakeman.ExtensionManager"
)

# Generic installer: sw_install "Name" "repo pkgs" "AUR pkgs" "flatpak app id"
sw_install() {
  local name=$1 pkgs=$2 aur=$3 fp=$4
  if [[ -n $pkgs ]]; then
    # shellcheck disable=SC2086
    if pac $pkgs; then ok "$name installed (repo)."; return 0; fi
    warn "$name: repo install failed."
  fi
  if [[ -n $aur ]]; then
    # shellcheck disable=SC2086
    if aur_install $aur; then ok "$name installed (AUR)."; return 0; fi
    warn "$name: AUR install failed."
  fi
  if [[ -n $fp ]]; then
    info "$name: falling back to Flathub."
    flathub_enabled || step_flathub || return 1
    if run flatpak install -y --noninteractive flathub "$fp"; then ok "$name installed (Flathub)."; return 0; fi
  fi
  return 1
}

# Install one app from the SOFTWARE table, running its hooks if it has any.
sw_app() {
  local key=$1 name=$2 pkgs=$3 aur=$4 fp=$5
  if declare -F "sw_pre_$key" >/dev/null && ! "sw_pre_$key"; then pkgs=""; aur=""; fi
  if sw_install "$name" "$pkgs" "$aur" "$fp"; then
    if declare -F "sw_post_$key" >/dev/null; then "sw_post_$key"; fi
    return 0
  fi
  if declare -F "sw_fallback_$key" >/dev/null && "sw_fallback_$key"; then return 0; fi
  err "$name could not be installed."; return 1
}

# Is an app installed?  Prints a status token (see render_status).
sw_status() {
  local key=$1 pkgs=$2 aur=$3 fp=$4
  # shellcheck disable=SC2086
  if [[ -n $pkgs ]] && have $pkgs; then echo ok; return; fi
  # shellcheck disable=SC2086
  if [[ -n $aur ]] && have $aur; then echo ok; return; fi
  if [[ -n $fp ]] && flatpak info "$fp" >/dev/null 2>&1; then echo ok; return; fi
  if declare -F "sw_status_$key" >/dev/null; then "sw_status_$key"; fi
}

# ----- Brave Origin: Brave only publishes .deb/.rpm repos, so on Arch it comes
#       from the AUR package that repackages Brave's release.
# Install Chrome Web Store extensions into Brave via managed policy.
# Brave fetches and auto-updates them from the Web Store on next start.
BRAVE_POLICY_FILE="/etc/brave/policies/managed/postinstall-extensions.json"
BRAVE_EXTENSIONS=(
  "nngceckbapebfimnlniiiahkandclblb"   # Bitwarden Password Manager
)
sw_post_brave() {
  local mode="normal_installed" id first=1
  echo
  echo "    Adding the Bitwarden extension via Brave's managed policy."
  echo "    Brave will show 'Managed by your organisation' and the extension"
  echo "    can't be removed from inside Brave (edit/delete $BRAVE_POLICY_FILE instead)."
  if opt OPT_BRAVE_LOCK_BITWARDEN "Lock Bitwarden fully (can't even be switched off)"; then mode="force_installed"; fi
  install -d -m 0755 "$(dirname "$BRAVE_POLICY_FILE")"
  {
    echo '{'
    echo '  "ExtensionSettings": {'
    for id in "${BRAVE_EXTENSIONS[@]}"; do
      [[ $first -eq 1 ]] || echo ','
      first=0
      printf '    "%s": {\n      "installation_mode": "%s",\n      "update_url": "https://clients2.google.com/service/update2/crx"\n    }' "$id" "$mode"
    done
    echo
    echo '  }'
    echo '}'
  } >"$BRAVE_POLICY_FILE"
  chmod 0644 "$BRAVE_POLICY_FILE"
  if command -v python3 >/dev/null && ! python3 -m json.tool "$BRAVE_POLICY_FILE" >/dev/null 2>&1; then
    err "Policy file is not valid JSON - removing it."; rm -f "$BRAVE_POLICY_FILE"; return 1
  fi
  ok "Bitwarden extension queued ($mode) - it appears next time Brave starts (check brave://policy)."
}

sw_fallback_brave() {
  warn "Brave Origin could not be installed from the AUR."
  echo "    The only Flathub fallback is regular Brave (com.brave.Browser), NOT Brave Origin."
  opt OPT_BRAVE_FLATHUB_FALLBACK "Install regular Brave from Flathub instead" || return 1
  sw_install "Brave (Flathub)" "" "" com.brave.Browser || return 1
  warn "The Flatpak can't read host policies - add the Bitwarden extension from the Web Store yourself."
}

sw_status_brave() {
  flatpak info com.brave.Browser >/dev/null 2>&1 && echo "warn:regular Brave (Flathub), not Origin"
}

# ----- VLC: Arch splits VLC's plugins out; add the full set ---------------------
sw_post_vlc() {
  pac vlc-plugins-all || warn "vlc-plugins-all not installed - some formats may not play."
}

# ----- Mullvad VPN: the daemon must be running for the app to connect -----------
sw_post_mullvad() {
  run systemctl enable --now mullvad-daemon.service || warn "Could not start mullvad-daemon"
}

# ----- Claude Code -------------------------------------------------------------
sw_fallback_claude_code() {
  # No Flatpak exists; the fallback is Anthropic's native per-user installer
  warn "AUR install failed - falling back to Anthropic's native installer (per-user, ~/.local/bin)."
  local u; u="$(desktop_user)" || { err "No desktop user (run via sudo) - can't do the per-user install."; return 1; }
  if as_user bash -c 'set -o pipefail; curl -fsSL https://claude.ai/install.sh | bash' 2>&1 | tee -a "$LOG"; [[ ${PIPESTATUS[0]} -eq 0 ]]; then
    ok "Claude Code installed for $u in ~/.local/bin (make sure that's on your PATH)."; return 0
  fi
  return 1
}

sw_status_claude_code() {
  local home; home="$(user_home)" || return 0
  [[ -x $home/.local/bin/claude ]] && echo ok
}

sw_run() {
  local i=$1 key label pkgs aur fp rc
  IFS='|' read -r key label pkgs aur fp <<<"${SOFTWARE[$i]}"
  echo; echo "${C_B}── Software: $label ──${C_0}"
  sw_app "$key" "$label" "$pkgs" "$aur" "$fp"; rc=$?
  case $rc in
    0) SW_RESULT[$key]="${C_G}done${C_0}" ;;
    2) SW_RESULT[$key]="${C_Y}skipped${C_0}" ;;
    *) SW_RESULT[$key]="${C_R}FAILED${C_0}" ;;
  esac
}

software_menu() {
  local choice tok i key label pkgs aur fp st
  while true; do
    echo
    echo "${C_B}Software${C_0}   (repos first, then AUR, then Flathub)"
    echo "────────────────────────────────────────────────────────────"
    for i in "${!SOFTWARE[@]}"; do
      IFS='|' read -r key label pkgs aur fp <<<"${SOFTWARE[$i]}"
      st="${SW_RESULT[$key]:-}"
      [[ -n $st ]] || st="$(render_status "$(sw_status "$key" "$pkgs" "$aur" "$fp")")"
      printf "  %2d) %-56s %s\n" $((i+1)) "$label" "$st"
    done
    echo "   A) All of the above"
    echo "   B) Back to main menu"
    echo
    read -rp "Select app(s), e.g. 1 3 6, or A: " choice || return 0
    for tok in ${choice//,/ }; do
      case ${tok^^} in
        A) for i in "${!SOFTWARE[@]}"; do sw_run "$i"; done ;;
        B|Q) return 0 ;;
        *) if [[ $tok =~ ^[0-9]+$ ]] && (( tok >= 1 && tok <= ${#SOFTWARE[@]} )); then
             sw_run $((tok-1))
           else
             warn "Unknown option: $tok"
           fi ;;
      esac
    done
  done
}

# =============================================================================
#  STATUS  - what's already on this machine, shown in the menus.
#  Each status_<step> prints one token:  ok | na:<why> | warn:<note> | (nothing)
# =============================================================================
render_status() {
  case ${1:-} in
    ok)     echo "${C_G}✔ installed${C_0}" ;;
    na:*)   echo "${C_D}n/a - ${1#na:}${C_0}" ;;
    warn:*) echo "${C_Y}${1#warn:}${C_0}" ;;
  esac
}

accent_installed() { extension_installed "$ACCENT_UUID"; }

status_update() {     # can't tell "fully updated" offline - only flag a pending kernel reboot
  [[ -d /usr/lib/modules/$(uname -r) ]] || echo "warn:reboot to use the newest kernel"
}
status_codecs()  { have gst-plugins-ugly gst-libav libdvdcss && echo ok; }
status_drivers() {
  if lspci -nn | grep -i 'network controller' | grep -qi broadcom && [[ ${OPT_BROADCOM_WL,,} == y* ]] && ! have broadcom-wl-dkms; then
    echo "warn:broadcom-wl not installed"; return
  fi
  have linux-firmware sof-firmware alsa-firmware && echo ok
}
status_devtools() {
  have base-devel git || return
  # shellcheck disable=SC2046
  have $(kernel_header_pkgs) || { echo "warn:headers missing for a kernel"; return; }
  echo ok
}
status_snapshots() {
  [[ $(findmnt -n -o FSTYPE /) == btrfs ]] || { echo "na:root is not Btrfs"; return; }
  [[ -f /etc/snapper/configs/root ]] && have snap-pac && echo ok
}
status_flathub()  { flathub_enabled && echo ok; }
status_firmware() { :; }   # needs a network check - only known after running the step
status_gnome() {
  command -v gnome-shell >/dev/null || { echo "na:GNOME not installed"; return; }
  have gnome-tweaks || return
  local row id name uuid missing=0
  [[ ${OPT_ACCENT_COLOR,,} == y* ]] && ! accent_installed && missing=1
  for row in "${GNOME_EXTENSIONS[@]}"; do
    IFS='|' read -r id name <<<"$row"
    uuid="$(ego_uuid "$id")"
    [[ -n $uuid ]] && extension_installed "$uuid" || missing=$((missing+1))
  done
  if [[ $missing -gt 0 ]]; then echo "warn:$missing extension(s) not installed"; else echo ok; fi
}
status_msfonts()  { [[ -f /usr/share/fonts/msttcore/arial.ttf ]] && echo ok; }
status_openssl3() { [[ -e /usr/lib/libssl.so.3 ]] && echo ok; }

# ---------- menu -------------------------------------------------------------
STEPS=(update codecs drivers devtools snapshots flathub firmware gnome msfonts openssl3)
LABELS=(
  "Update system (pacman -Syu, AUR via paru)"
  "Media codecs (GStreamer, VA-API, DVD, rar/7z)"
  "Other drivers & firmware (Broadcom Wi-Fi, audio fw)"
  "Build tools (base-devel, kernel headers)"
  "Btrfs snapshots (snapper, snap-pac, boot menu)"
  "Flathub"
  "Firmware updates (fwupd / LVFS)"
  "GNOME tweaks (buttons, tray, accent colour, Ext. Mgr)"
  "Microsoft core fonts (Arial, Times, Verdana...)"
  "OpenSSL 3 compat libs (VS Code & vendor apps)"
)
EXTRAS_FROM=4   # index of the first step listed under "Extras"
# Order used by 'A': snapshot first so there's a rollback point, firmware last
ALL_ORDER=(snapshots update codecs drivers devtools flathub gnome msfonts openssl3 firmware)

run_step() {
  local i=$1 name=${STEPS[$1]}
  echo; echo "${C_B}── Step $((i+1)): ${LABELS[$i]} ──${C_0}"
  "step_$name"; local rc=$?
  case $rc in
    0) RESULT[$name]="${C_G}done${C_0}" ;;
    2) RESULT[$name]="${C_Y}skipped${C_0}" ;;
    *) RESULT[$name]="${C_R}FAILED${C_0}" ;;
  esac
}

show_menu() {
  local i name st
  echo
  echo "${C_B}${PRETTY_NAME:-CachyOS} post-install${C_0}   kernel $(uname -r)"
  echo "────────────────────────────────────────────────────────────"
  for i in "${!STEPS[@]}"; do
    name=${STEPS[$i]}
    [[ $i -eq $EXTRAS_FROM ]] && echo "  ── Extras ──"
    st="${RESULT[$name]:-}"                      # this run's result wins; otherwise detect
    [[ -n $st ]] || st="$(render_status "$("status_$name")")"
    printf "  %2d) %-56s %s\n" $((i+1)) "${LABELS[$i]}" "$st"
  done
  echo "   A) All of the above (takes a snapshot first)"
  echo "   S) Software…  (Brave, VLC, VS Code, Claude Code…)"
  echo "   Q) Quit"
  echo
}

handle_choice() {
  local tok
  for tok in ${1//,/ }; do
    case ${tok^^} in
      A) local n i
         for n in "${ALL_ORDER[@]}"; do
           for i in "${!STEPS[@]}"; do [[ ${STEPS[$i]} == "$n" ]] && run_step "$i"; done
         done ;;
      S) software_menu ;;
      Q) return 1 ;;
      *) if [[ $tok =~ ^[0-9]+$ ]] && (( tok >= 1 && tok <= ${#STEPS[@]} )); then
           run_step $((tok-1))
         else
           warn "Unknown option: $tok"
         fi ;;
    esac
  done
}

finish() {
  echo
  echo "${C_B}Summary${C_0}"
  for i in "${!STEPS[@]}"; do
    [[ -n ${RESULT[${STEPS[$i]}]:-} ]] && printf "  %-58s %s\n" "${LABELS[$i]}" "${RESULT[${STEPS[$i]}]}"
  done
  local key label rest
  for i in "${!SOFTWARE[@]}"; do
    IFS='|' read -r key label rest <<<"${SOFTWARE[$i]}"
    [[ -n ${SW_RESULT[$key]:-} ]] && printf "  %-58s %s\n" "$label" "${SW_RESULT[$key]}"
  done
  echo "  Log: $LOG"
  cleanup_aur_sudoers
  if [[ $NEED_REBOOT -eq 1 ]]; then
    if opt OPT_REBOOT_WHEN_DONE "Reboot now"; then systemctl reboot
    else warn "A reboot is needed to finish - reboot when convenient."; fi
  fi
}

# Non-interactive: arguments on the command line
if [[ $# -gt 0 ]]; then
  handle_choice "$*"; finish; exit 0
fi

while true; do
  show_menu
  read -rp "Select step(s), e.g. 1 3 5, or A: " choice || break
  handle_choice "$choice" || break
done
finish
