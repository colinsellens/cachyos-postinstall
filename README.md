# CachyOS post-install

One script that takes a fresh CachyOS install with the GNOME desktop to a finished desktop: updates, codecs, firmware, snapshots, software, GNOME extensions and settings.

It's a port of [fedora45postinstall](https://github.com/colinsellens/fedora45postinstall). It runs unattended. Every choice is a setting at the top of the script rather than a question, and the menus show what is already installed on the machine.

## Quick start

```bash
git clone https://github.com/colinsellens/cachyos-postinstall.git
cd cachyos-postinstall
sudo ./cachyos-postinstall.sh
```

| Command | What it does |
|---|---|
| `sudo ./cachyos-postinstall.sh` | Interactive menu |
| `sudo ./cachyos-postinstall.sh A` | Run every step (1–10) |
| `sudo ./cachyos-postinstall.sh 2 5` | Run selected steps |
| `sudo ./cachyos-postinstall.sh S` | Open the software menu |

Run it with `sudo` from your own desktop session, not as root directly. The GNOME step applies extensions and settings to the user who ran `sudo`, and AUR packages are built as that user.

The script also works on its own, without the rest of the repo. In that case the bundled extension and wallpaper are downloaded from this repo on GitHub.

## What it does

| # | Step | Details |
|---|---|---|
| 1 | Update system | `pacman -Syu`, then AUR packages with `paru -Sua` |
| 2 | Media codecs | GStreamer plugins, VA-API hardware decode, DVD, rar/7z |
| 3 | Other drivers and firmware | Broadcom Wi-Fi (DKMS), audio firmware |
| 4 | Build tools | base-devel, git, headers for every installed kernel |
| 5 | Btrfs snapshots | snapper, snap-pac (a snapshot around every pacman run), snapshots in the Limine or GRUB boot menu |
| 6 | Flathub | the full catalogue |
| 7 | Firmware updates | fwupd / LVFS |
| 8 | GNOME | extensions, settings, keyboard shortcuts, wallpaper |
| 9 | Microsoft core fonts | Arial, Times New Roman, Verdana and friends |
| 10 | OpenSSL 3 compatibility | for VS Code and other vendor apps; does nothing while Arch's own OpenSSL is 3.x |

`A` runs them in a safe order: a snapshot first so there is a rollback point, firmware last. It does not include the software menu; run `S` for that.

## Left to CachyOS

Compared with the Fedora script, these are deliberately missing. CachyOS already handles them, and doing them a second time could break a standard install:

| Not done here | Why |
|---|---|
| NVIDIA driver | CachyOS's hardware detection (`chwd`) installs it with prebuilt modules for its kernels. A second driver would conflict. |
| Extra repos (RPM Fusion's role) | CachyOS's own repos plus the AUR cover it. Mixing in more third-party repos is a common cause of breakage. |
| Mesa and Vulkan drivers | CachyOS builds its own; the script never replaces them. |
| Gaming (Steam, Proton, GameMode…) | Already set up by CachyOS. |
| VMware modules and Secure Boot | Not used on this install. |
| Kernels, mirrors, `pacman.conf` | Left as CachyOS configured them. |

Packages are installed with `pacman -S --needed --noconfirm`. With `--noconfirm`, pacman answers "no" when a package would replace one that's already installed, so the install fails instead of removing something CachyOS put there.

## The AUR

Some apps aren't in the CachyOS or Arch repos, so they come from the AUR, built with `paru` (installed by CachyOS) as your own user.

So builds don't stop to ask for your password, the script lets your user run `pacman` through `sudo` without one for the length of the run only. The rule is a file in `/etc/sudoers.d/`, checked with `visudo` first and deleted when the script exits.

AUR packages are written by users, not by Arch or CachyOS, and the script installs them without showing you the build files. Set `OPT_AUR=n` to turn the AUR off entirely.

## Software

The software menu (`S`) installs each app from the CachyOS/Arch repos first, then the AUR, then Flathub where a Flatpak exists.

| App | Source |
|---|---|
| Brave Origin | AUR `brave-origin-bin`, plus the Bitwarden extension through a managed policy |
| qBittorrent | Arch repo, Flathub fallback |
| VLC | Arch repo, with all its plugins; Flathub fallback |
| Bitwarden | Arch repo, Flathub fallback |
| Mullvad VPN | AUR `mullvad-vpn-bin`; its daemon is started |
| VS Code | AUR `visual-studio-code-bin` (Microsoft's build), Flathub fallback |
| Claude Code | AUR `claude-code`, Anthropic's native installer as fallback |
| Extension Manager | Arch repo, Flathub fallback |

To add an app, add one line to the `SOFTWARE` table in the script:

```
"key|Menu label|repo package(s)|AUR package(s)|Flathub app ID"
```

Leave any field empty to skip it. An app can also define `sw_pre_<key>`, `sw_post_<key>`, `sw_fallback_<key>` and `sw_status_<key>` functions, which are picked up by name.

## Snapshots

Step 5 only runs when `/` is Btrfs, which is the CachyOS default.

- If CachyOS already set up snapper, its configuration is kept as it is. Otherwise a `root` config is created with no hourly snapshots, keeping the last 10.
- snap-pac takes a snapshot before and after every pacman transaction.
- With **Limine** (CachyOS's default boot loader), `limine-snapper-sync` adds snapshots to the boot menu. With **GRUB**, `grub-btrfs` does. With systemd-boot or rEFInd, snapshots can't be booted; restore them with Btrfs Assistant instead.
- If `/.snapshots` already exists but snapper has no config for it, the step stops rather than rearrange your subvolumes.

## GNOME extensions

Step 8 installs and enables these. They take effect at your next log-in.

| Extension | Source |
|---|---|
| [Accent Color Everywhere](https://framagit.org/Fred6681/accent-color-everywhere) | Bundled in `extensions/` |
| AppIndicator (tray icons) | Arch package, extensions.gnome.org fallback |
| Dash to Dock | Arch package, extensions.gnome.org fallback |
| [User Themes](https://extensions.gnome.org/extension/19/user-themes/) | extensions.gnome.org |
| [Caffeine](https://extensions.gnome.org/extension/517/caffeine/) | extensions.gnome.org |
| [GSConnect](https://extensions.gnome.org/extension/1319/gsconnect/) | extensions.gnome.org |
| [Clipboard Indicator](https://extensions.gnome.org/extension/779/clipboard-indicator/) | extensions.gnome.org |
| [Desktop Icons NG (DING)](https://extensions.gnome.org/extension/2087/desktop-icons-ng-ding/) | extensions.gnome.org |
| [Transparent Top Bar (Adjustable transparency)](https://extensions.gnome.org/extension/3960/transparent-top-bar-adjustable-transparency/) | extensions.gnome.org |

Extension Manager and GNOME Tweaks are installed alongside them.

To add an extension from extensions.gnome.org, add one line to the `GNOME_EXTENSIONS` table, using the number from its URL:

```
"517|Caffeine"
```

The script downloads the build that matches your GNOME Shell version. If there isn't one, that extension is reported and skipped. Extensions already installed are skipped on later runs.

If the Accent Color Everywhere folder on the machine is a git checkout, the script leaves it untouched, so a working copy is never overwritten.

## Settings

Everything below lives in the `SETTINGS` block at the top of the script.

### GNOME settings applied by step 8

| Area | Setting |
|---|---|
| Appearance | Dark style |
| Appearance | Background set to `wallpapers/forest-fog.jpg` |
| Mouse and touchpad | Pointer speed 75%, tap to click |
| Power | Screen blanks after 15 minutes; no automatic suspend when plugged in |
| Keyboard | Log out is Ctrl+Alt+L |
| Keyboard | Custom shortcut "Resources": Ctrl+Alt+Del runs `gnome-system-monitor` |
| Windows | Minimise and maximise buttons |
| Top bar | Battery percentage, weekday in the clock, hot corner off |
| Display | Night light on |
| Files | Folders sorted before files |

Three tables control these:

- `GNOME_SETTINGS`: one `"schema key value"` line per setting. Settings belonging to an installed extension work too; examples for Accent Color Everywhere are included, commented out.
- `CUSTOM_SHORTCUTS`: one `"name | command | key combination"` line per shortcut. Existing shortcuts are kept.
- `WALLPAPER`: an image in this repo. Set it to empty to leave the background alone.

### Choices

Each is `y` or `n`. Override one for a single run without editing the script:

```bash
sudo OPT_BOOT_SNAPSHOTS=n ./cachyos-postinstall.sh 5
```

| Setting | Default | Step | Meaning |
|---|---|---|---|
| `OPT_AUR` | y | all | Allow AUR packages (built with paru) |
| `OPT_AUR_UPDATE` | y | 1 | Update AUR packages along with the system |
| `OPT_BROADCOM_WL` | n | 3 | Proprietary Broadcom Wi-Fi driver, if a Broadcom chip is found |
| `OPT_BOOT_SNAPSHOTS` | y | 5 | Put snapshots in the Limine or GRUB boot menu |
| `OPT_APPLY_FIRMWARE` | y | 7 | Apply firmware updates (`n` only lists them) |
| `OPT_ACCENT_COLOR` | y | 8 | Accent Color Everywhere extension |
| `OPT_APPINDICATOR` | y | 8 | AppIndicator tray icons |
| `OPT_DASH_TO_DOCK` | y | 8 | Dash to Dock |
| `OPT_MSFONTS_EULA` | y | 9 | You accept the [Microsoft core fonts EULA](https://corefonts.sourceforge.net/eula.htm) |
| `OPT_BRAVE_LOCK_BITWARDEN` | n | S | Force-install Bitwarden in Brave so it can't be switched off |
| `OPT_BRAVE_FLATHUB_FALLBACK` | n | S | Install regular Brave from Flathub if Brave Origin fails |
| `OPT_REBOOT_WHEN_DONE` | y | end | Reboot automatically if a step needs it |

## Good to know

- **No questions:** nothing stops to ask for input. The only password you type is the `sudo` one at the start.
- **Status:** the menus show what is already installed, read from the system, so they are accurate after a reboot. Steps 1 and 7 stay blank because checking them needs the network.
- **Re-running is safe:** steps skip or refresh what is already there.
- **Log:** everything is written to `/var/log/cachyos-postinstall.log`.
- **Other Arch-based systems:** the script warns but carries on; most steps should still work.

## Licence

The script is free software, licensed under the [GNU General Public License v3.0 or later](LICENSE) (GPL-3.0-or-later).

The wallpaper is not covered by the GPL. `wallpapers/forest-fog.jpg` is ["aerial view of pine trees in mist"](https://unsplash.com/photos/aerial-view-of-pine-trees-in-mist-OYFHT4X5isg) by Dan Otis, used under the [Unsplash License](https://unsplash.com/license).

In short, for the script: you may use, study, change and share it. If you pass it on, changed or not, you must pass it on under the same licence, keep the copyright and licence notices, and make the source available. It comes with no warranty.

## Credits

- **colinsellens:** author and maintainer.
- **Claude** (Anthropic's AI model): wrote much of the script and this README, working with the author.
- **Fred6681:** [Accent Color Everywhere](https://framagit.org/Fred6681/accent-color-everywhere), bundled in `extensions/` under its own GPL-3.0-or-later licence.
- **Dan Otis** ([@danotis](https://unsplash.com/@danotis) on Unsplash): the wallpaper photo.
- The authors of the other extensions and apps this script installs.
