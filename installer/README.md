# Installer ISO

A USB stick that installs the image. It boots straight into a small text installer that asks
four things: which system (each flavor, from your own registry or from GitHub), which disk,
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
any image writer) and boot it. UEFI only. A signed stick works with Secure Boot on: the first boot
enrolls the keys from the stick, once per computer (steps in
[docs/security.md](../docs/security.md#secure-boot)). The install needs a network connection: wired works by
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
  `/var/log/installer.log`. For debugging over the network, sshd is installed but not started,
  and it only takes keys: on tty2,
  `mkdir -p /root/.ssh && curl https://github.com/<you>.keys > /root/.ssh/authorized_keys`, then
  `systemctl start sshd`. Its host keys are new on every boot. It boots with `nomodeset`: the console stays on the firmware's
  framebuffer, so the installer works even when a graphics driver (amdgpu) fails to start.
- **`build.sh`** runs in a privileged Arch container (mkarchiso needs root and loop devices). It
  fills in the profile from `settings.env`, writes the installer's image list and runs mkarchiso.
  With the Secure Boot key, `secureboot.sh` then repacks the ISO (below).

## The systems it offers

`build.sh` writes the image list (`/etc/installer.conf`) from the repo: every folder in
`flavors/`, each one twice:

- **your registry** (shown as "home registry"): `<REGISTRY>/<IMAGE_NAME>-<flavor>:latest`, where
  `just push` pushes. Not in the ISO GitHub Actions builds, which can't reach it.
- **GitHub**: `ghcr.io/<owner of GITHUB_REPO>/<IMAGE_NAME>-<flavor>:latest`, where the GitHub
  Actions build pushes

The installed system updates (`bootc upgrade`) from the one picked. A new flavor shows up by
itself on the next ISO build; give it a nicer name in `build.sh` (`kde` is shown as "KDE Plasma").

The list comes from the folders, not from what's pushed: a new flavor needs `just push <flavor>`
for your registry; GitHub builds every folder in `flavors/` on its own. So right after
you pick a system, the installer looks it up in its registry and checks its signature, and asks
again if it isn't there, can't be reached or isn't signed, before anything is erased.

### Signed images only

The live system takes the same rules as an installed one ([signed updates](../docs/security.md#signed-updates)): our images must
be signed with the key in `cosign.pub`. `build.sh` runs `registries.sh` (shared with the image), which puts the key, the rules
(`/etc/containers/<IMAGE_NAME>-policy.json`, under its own name because containers-common owns
`policy.json`) and the `registries.d` file into the ISO, and the installer copies the rules over
`policy.json` when it starts.

The check before anything is erased uses skopeo, not podman: podman's store isn't usable until the
target disk is mounted. skopeo has no check-only mode, so the installer copies the image to a
registry that doesn't exist (`127.0.0.1:1`). skopeo checks the signature before it copies anything:
an unsigned image is rejected there ("Source image rejected"), a signed one gets as far as the first
layer and fails on that address, with nothing downloaded. `podman pull` checks again when it
downloads the image.

## Secure Boot

The stick starts the same chain as the installed system
([how it's sealed](../docs/security.md#how-its-sealed)), with the live system's kernel, initramfs and
command line in one signed UKI, `arch/boot/x86_64/installer.efi`.

`secureboot.sh` repacks the ISO mkarchiso made, with xorriso, as the Arch wiki describes (Unified
Extensible Firmware Interface/Secure Boot, "ISO repacking"). It builds the UKI with ukify, signs it
and systemd-boot with the stick's own key, `secureboot/installer.key` (`just installer::key` makes
it), and puts them, shim, MokManager (`mmx64.efi`) and two certificates at the top of the stick
(`installer.cer` to start it, `MOK.cer` for the installed system) in both the EFI partition and
the ISO 9660 file system. shim comes from the Containerfile's `shim` stage, which the justfile builds and mounts. The
UKI's command line is fixed, so the separate serial-console entry is folded into the one boot entry:
it writes to the screen and the serial port. Without `secureboot/installer.key` the ISO stays
unsigned and needs Secure Boot off.

Why not the system's key: the stick logs in root by itself, and PCR 7 records which certificate
approved the boot, not what booted. Signed with `MOK.key` it measured the same PCR 0 and 7 as the
installed system, and from its root shell the TPM unlocked a disk enrolled without a PIN
(VM test: `systemd-pcrextend --pcr=0 os-separator`, the same for 7, then `systemd-cryptsetup
attach … tpm2-device=auto`). With its own certificate, PCR 7 differs. Sticks built before this
change are still signed with `MOK.key`: don't keep them.

## Tested

- **Real hardware** (three computers, all encrypted): installs from this ISO, with Secure Boot off
  and from the signed stick with it on; `bootc upgrade` and `bootc switch` between flavors;
  `secureboot-enroll` on a signed install made with Secure Boot off; an install over Wi-Fi
  (`nmtui` from the installer) from ghcr.io.
- **VMs**: installs from your registry and from ghcr.io, with and without encryption; the image
  check refusing a tag that isn't there; Secure Boot with Fedora's OVMF, which has Microsoft's keys
  (`edk2-ovmf`'s `OVMF_CODE_4M.secboot`; Arch's OVMF has none, so `just installer::vm` runs with
  Secure Boot off): enrolling from the stick, encrypted and plain installs; TPM unlock with
  `tpm-enroll` (unlocks with Secure Boot on, asks for the passphrase with it off); the stick's own
  key: with `installer.cer` enrolled too, the installed system still unlocks by itself, and from the
  stick's root shell the TPM refuses, even after replaying the os-separator into PCR 0 and 7.
  A stick made from a public signed image (`just disk-image`) booted on a TPM-enrolled machine with
  the same PCR 0 and 7, and without a PIN its root shell unlocked the disk. With `tpm-enroll`'s PIN:
  the boot asks for the PIN, a wrong one is asked again, the stick gets nothing without it, three
  wrong guesses put the TPM in lockout (then even the right PIN fails and the passphrase is asked).

## Encryption

The installer sets up a passphrase (LUKS2), asked for at boot unless you later let the TPM unlock it
with a PIN (`tpm-enroll`, [why a PIN](../docs/security.md#encryption)). The initramfs unlocks it as
`/dev/mapper/root`, and
waits at the prompt as long as it takes (dracut module `wait-for-passphrase`: otherwise systemd gives
up on the root device after 90 seconds and the boot ends in emergency mode).

- **Image with a UKI** (signed builds): nothing on the kernel command line. A UKI's command line is
  built in and the same everywhere, and bootc refuses `--karg` for it. systemd-gpt-auto-generator
  in the initramfs finds the root partition by its type (Linux root x86-64, set by the installer)
  and unlocks it.
- **Image without one** (unsigned builds): `rd.luks.name=<uuid>=root` on the kernel command line.
  The installer passes that to bootc as `--karg` and checks every boot entry has it.

The installer tells them apart by looking for `/boot/EFI/Linux/*.efi` in the image.

The initramfs is built in the image, so the keyboard layout at the unlock prompt is the image's
`CONSOLE_KEYMAP`. The live system uses the same layout, so the passphrase is typed the same way
both times.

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
  installed system's weekly `fstrim.timer` (without it, both failed quietly). The trim at the
  end stops after a minute: on a worn Samsung 960 EVO it ran for over ten minutes with nothing on
  screen, and `fstrim.timer` finishes it later anyway. Older installs:
  `sudo cryptsetup --allow-discards --persistent refresh root` once. Check with
  `sudo fstrim -v /sysroot` (the ext4 root; `/` is the read-only composefs mount).
- **The live system runs systemd-timesyncd**, and the installer waits up to 15 s for the clock
  after the network is up: HTTPS to ghcr.io fails on a clock that's far off (a flat CMOS battery).
- **ext4 with `-O verity`**: composefs uses fs-verity.
- **The hostname goes in the deployment's own `/etc`** (`/mnt/state/deploy/<id>/etc`), the one
  the system boots with. `/mnt/etc` is never used.
