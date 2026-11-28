# mintuOS

A Debian 13 (trixie) based OS in two editions, built as bootable hybrid ISOs
(USB or DVD, legacy BIOS **and** UEFI, Secure Boot via Debian's signed shim).

| Edition | Contents |
|---|---|
| **Desktop** | KDE Plasma laid out like Windows (taskbar, start menu, Breeze Twilight), Firefox, LibreOffice, VLC, Discover + Flathub app store, Calamares graphical installer, ~55 pentest tools, ~28 forensics tools |
| **Server**  | Headless, hardened SSH, Docker + Compose, node-exporter, chrony |

**Both:** ufw firewall (deny incoming), AppArmor, fail2ban, auditd, automatic security
updates, ClamAV, rkhunter/chkrootkit, AIDE, kernel sysctl hardening, weekly Lynis audit,
root account locked (use `sudo`), all non-free firmware + CPU microcode for wide hardware support.

**Forensic Mode** (boot menu entry): every disk is forced read-only and never auto-mounted,
so evidence drives are not modified.

**mintuOS features:** `mintuos` Control Center (status, safe updates with snapshot, security scan,
privacy mode, USB lock, disk lock, forensic imaging, panic button, app bundles for Windows/Android/
gaming/dev/VMs). Full illustrated guide: `docs/mintuOS_Guide.pdf` (rebuild: `docs/make_pdf.ps1`).

## Hardware
x86-64 (amd64) PCs, laptops and servers, roughly 2010 and newer. Not ARM
(Raspberry Pi, Apple M-series): that needs a separate arm64 build.
Desktop: 4 GB RAM, 40 GB disk recommended. Server: 1 GB RAM, 10 GB disk.

## Build (one-time setup on this Windows PC)
1. Admin PowerShell: `wsl --install -d Debian` then reboot, open "Debian", create a user.
2. In Debian:
   ```bash
   sudo apt update && sudo apt install -y live-build
   cd /mnt/c/Users/<you>/Downloads/patchscripts/mintuOS
   sudo ./build.sh desktop     # or: server | all
   ```
   Builds run in `/var/tmp/mintuos-build` (native Linux disk), take 30-90 min,
   need ~30 GB free and internet. ISOs land in `mintuOS/out/` with `.sha256` files.

Any Debian 13 machine or VM works too.

## Install on hardware
Write the ISO to a USB stick (8 GB+) with **balenaEtcher**, **Ventoy**, or **Rufus (DD mode)**,
boot from it. Menu: *mintuOS Live*, *Forensic Mode*, *Install* (text) / *Graphical install*.
Desktop also has an **Install mintuOS** icon (Calamares) in the live session.

Live login: user `mintu`, password `live`.

## After building, check
* `/usr/share/mintuos/tools-install-report.txt` on the desktop ISO lists every tool as OK/FAIL.
  Kali-only tools (metasploit, burpsuite, ...) come from the Kali repo at low priority and can
  fail when Kali's libraries are ahead of Debian stable; Debian-packaged tools are reliable.

## Notes
* Pentest tools are for systems you own or are authorised to test.
* Docker publishes container ports past ufw; firewall containers with `DOCKER-USER` rules.
* The text installer (debian-installer) still shows some Debian wording.

## Layout
```
build.sh                 build script
shared/                  both editions: packages, hardening, branding, forensic mode, boot menu
desktop/                 KDE + tools lists (includes.chroot/usr/share/mintuos/tools/*.txt)
server/                  server packages, SSH + fail2ban config
```
Add packages: append to a `*.list.chroot` file (must exist in Debian) or to the tools `.txt`
lists (best-effort, may come from Kali).
