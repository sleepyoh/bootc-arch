# Installer ISO

A USB stick that installs the image. It boots straight into a small text installer that asks
four things: which system (each flavor, from the home registry or from GitHub), which disk,
whether to encrypt it, and the computer's name. Then it downloads the image and installs it.
It doesn't ask for a user, language, keyboard or timezone: the image has those from
`settings.env`, and on the first boot `first-user.service` asks for a username and password on
the console.

```shell
just installer::iso       # build installer/output/<IMAGE_NAME>-installer-<date>-x86_64.iso
just installer::vm        # try it in a VM, with an empty 64G disk to install to
just installer::vm-disk   # then boot the installed disk
just installer::vm-clean  # remove the test disk, for a fresh install
```

Run them from the repo root. Inside `installer/`, `just` finds this folder's justfile on its own
and doesn't know the `installer::` prefix: there it's `just iso` and so on.

GitHub Actions (`.github/workflows/iso.yml`) builds the ISO when `installer/`, `flavors/`,
`secureboot/` or `settings.env` changes (the ISO holds the installer and the list of flavors, not
the images), or by hand with "Run workflow". Each build replaces the repo's one `installer`
release, with its `SHA256SUMS`.

Write the ISO to a USB stick (`dd if=<iso> of=/dev/sdX bs=4M oflag=direct status=progress`, or
any image writer) and boot it. UEFI only. Secure Boot can stay on: the first boot enrolls the key
from the stick, once per computer (steps in the main README's
[Secure Boot](../README.md#secure-boot)). The install needs a network connection: wired works by
itself, and the installer opens `nmtui` for Wi-Fi when there's no connection.

## How it works

- **The installer** is one bash script, `profile/airootfs/usr/local/bin/installer`. It
  partitions the disk (a 2 GiB EFI partition and an ext4 root, the same layout as
  `bootc install to-disk`), optionally puts LUKS2 under the root, downloads the image onto the
  target disk, and runs `bootc install to-filesystem --composefs-backend --bootloader systemd` from
  inside the image, like `just disk-image` does. Then it runs the image's
  `install-shim --boot-entry` (shim on the EFI partition, and a firmware boot entry for it, first
  in the boot order) and writes the hostname into the new system's `/etc`.
- **The live system** is a small Arch Linux built with [archiso](https://wiki.archlinux.org/title/Archiso)
  (`profile/`). tty1 logs in root and starts the installer. When it ends, a shell is left
  (`installer` starts it again). Ctrl+Alt+F2 is a second root shell, and the log is
  `/var/log/installer.log`. It boots with `nomodeset`: the console stays on the firmware's
  framebuffer, so the installer works even when a graphics driver (amdgpu) fails to start.
- **`build.sh`** runs in a privileged Arch container (mkarchiso needs root and loop devices). It
  fills in the profile from `settings.env`, writes the installer's image list and runs mkarchiso.
  With the Secure Boot key, `secureboot.sh` then repacks the ISO (below).

## The systems it offers

`build.sh` writes the image list (`/etc/installer.conf`) from the repo: every folder in
`flavors/` except `template`, each one twice:

- **home registry**: `<REGISTRY>/<IMAGE_NAME>-<flavor>:latest`, where `just push` pushes. Not in
  the ISO GitHub Actions builds: it's only reachable at home.
- **GitHub**: `ghcr.io/<owner of GITHUB_REPO>/<IMAGE_NAME>-<flavor>:latest`, where the GitHub
  Actions build pushes

The installed system updates (`bootc upgrade`) from the one picked. A new flavor shows up by
itself on the next ISO build; give it a nicer name in `build.sh` (`kde` is shown as "KDE Plasma").

The list comes from the folders, not from what's pushed: a new flavor needs `just push <flavor>`
for the home registry, and an entry in the build workflow's `matrix` for GitHub. So right after
you pick a system, the installer looks it up in its registry and asks again if it isn't there or
can't be reached, before anything is erased. That's `skopeo inspect`, not podman: podman's store
isn't usable until the target disk is mounted.

## Secure Boot

The stick starts like the installed system: shim (Fedora's, signed by Microsoft) as
`EFI/BOOT/BOOTx64.EFI`, systemd-boot next to it as `grubx64.efi` (the name shim starts), then a
UKI with the live system's kernel, initramfs and command line, `arch/boot/x86_64/installer.efi`.

`secureboot.sh` repacks the ISO mkarchiso made, with xorriso, as the Arch wiki describes (Unified
Extensible Firmware Interface/Secure Boot, "ISO repacking"). It builds the UKI with ukify in place
of the separate kernel and initramfs, signs it and systemd-boot with `secureboot/MOK.key`, and puts
them, shim, MokManager (`mmx64.efi`) and the certificate (`MOK.cer`, at the top of the stick) in
both the EFI partition and the ISO 9660 file system. The kernel isn't signed on its own (see
`finish/03secureboot.sh` for why). The UKI's command line is fixed, so the separate serial-console
entry is folded into the one boot entry: it writes to the screen and the serial port. shim comes
from the Containerfile's `shim` stage, which the justfile builds and mounts. Without
`secureboot/MOK.key` the ISO stays unsigned and needs Secure Boot off.

The installed system gets the same shim and systemd-boot from `install-shim`
(`system_files/usr/libexec/install-shim`), and systemd-boot starts the image's signed UKI.

Tested in a VM with Fedora's OVMF that has Microsoft's keys (`OVMF_CODE_4M.secboot` and
`OVMF_VARS_4M.secboot` from Fedora's `edk2-ovmf`; Arch's OVMF has no keys enrolled, so `just
installer::vm` runs with Secure Boot off): enroll from the stick, install encrypted and not
encrypted, boot to the login screen.

## Tested

On real hardware in December 2026, on three computers (two laptops and a desktop), all installed
with this ISO and encrypted:

- **The laptops** were installed with Secure Boot off, from the home registry, before the images
  were signed. Since then they have done regular `bootc upgrade`s and `bootc switch` between
  flavors, still unlocking and booting fine. Both then moved to the signed UKI images with a plain
  `bootc upgrade` (this needs the bootc fix in `patches/bootc/`), ran `secureboot-enroll`, and now
  boot with Secure Boot on.
- **The desktop** was installed from the signed stick with Secure Boot on. It boots sealed: shim,
  then systemd-boot, then the signed UKI with `verity=require`, unlocking the passphrase on the way.

In VMs: installs from the home registry and from ghcr.io, with and without encryption; the image
check refusing a tag that isn't there; the Secure Boot setup with Microsoft's keys (above); and the
bootc fix (Type 1 to UKI upgrade with and without LUKS, `/etc` merge, rollback both ways).

Not tested yet: Wi-Fi (`nmtui`) in the installer. TPM unlock was tested in a VM (Secure Boot on: it
unlocks without the passphrase; Secure Boot off: it asks for it again); the installer doesn't set
it up.

## Encryption

A passphrase only (LUKS2), typed at every boot. The initramfs unlocks it as `/dev/mapper/root`, and
waits at the prompt as long as it takes (dracut module `wait-for-passphrase`: otherwise systemd gives
up on the root device after 90 seconds and the boot ends in emergency mode).

- **Image with a UKI** (signed builds): nothing on the kernel command line. A UKI's command line is
  built in and the same everywhere, and bootc refuses `--karg` for it. systemd-gpt-auto-generator
  in the initramfs finds the root partition by its type (Linux root x86-64, set by the installer)
  and unlocks it.
- **Image without one** (unsigned builds): `rd.luks.name=<uuid>=root` on the kernel command line.
  The installer passes that to bootc as `--karg` and checks every boot entry has it (older bootc
  ignored `--karg` on composefs).

The installer tells them apart by looking for `/boot/EFI/Linux/*.efi` in the image.

The initramfs is built in the image, so the keyboard layout at the unlock prompt is the image's
`CONSOLE_KEYMAP`. The live system uses the same layout, so the passphrase is typed the same way
both times. The installer only sets up the passphrase. The initramfs can also unlock with the TPM,
but enrolling one is up to you (main README: Secure Boot).

## Rules that are easy to break

- **The image goes to the target disk, not RAM.** The live system runs from RAM, and the image is
  ~11 GB. The installer mounts the new root first and keeps podman's store and `/var/tmp` there
  (`/mnt/.installer`, removed at the end). That's why it needs disks of 40 GiB or more: for a
  while the downloaded image and the installed one are both on the disk.
- **The store is bind-mounted onto `/var/lib/containers`, not set with `podman --root` or a
  storage.conf.** bootc reads the image from the live system's `/var/lib/containers/storage`
  itself (through `/proc/1/root`), and also runs podman there to look it up. Anywhere else, or on
  the RAM-backed root, bootc fails with "'overlay' is not supported over overlayfs".
- **`--skip-finalize`.** bootc's last step remounts the target read-only, which fails ("mount point
  is busy") because the container bootc runs in is stored on the target, and the installer still
  writes to it afterwards. Instead the installer trims and unmounts at the end, which does the same.
- **Encrypted disks are opened with `--allow-discards --persistent`.** The flag is saved in the
  LUKS2 header, so every unlock passes TRIM through: the trim at the end works, and so does the
  installed system's weekly `fstrim.timer` (without it, both failed quietly). Disks installed
  before 2026-12-09 need it once: `sudo cryptsetup --allow-discards --persistent refresh root`.
  Check with `sudo cryptsetup status root` (`discards`) or `sudo fstrim -v /sysroot`. Not `/`:
  that's the read-only composefs mount, where fstrim always says "not supported"; the ext4 root
  is `/sysroot`.
- **The live system runs systemd-timesyncd**, and the installer waits up to 15 s for the clock
  after the network is up: HTTPS to ghcr.io fails on a clock that's far off (a flat CMOS battery).
- **ext4 with `-O verity`**: composefs uses fs-verity.
- **The hostname goes in the deployment's own `/etc`** (`/mnt/state/deploy/<id>/etc`), the one
  the system boots with. `/mnt/etc` is never used.
