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

GitHub Actions (`iso.yml`) rebuilds the ISO when the installer, the flavors, the settings or the
public keys change, or by hand with "Run workflow". The ISO holds the list of flavors, not the
images. Each build replaces the repo's one `installer` release, with its `SHA256SUMS`.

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
  `/var/log/installer.log`. It boots with `nomodeset`: the console stays on the firmware's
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
before your registry has it. GitHub builds every folder on its own.

### Signed images only

Right after you pick a system, before anything is erased, the installer checks that the image exists
and is signed with the key in `keys/cosign.pub`. If not, it asks again. The rules are the same as on
an installed system ([signed updates](../docs/security.md#signed-updates)).

skopeo has no check-only mode, so the installer copies the image to a registry that doesn't exist
(`127.0.0.1:1`). The signature is checked first: an unsigned image is rejected, a signed one fails
on that address with nothing downloaded. `podman pull` checks again.

## Secure Boot

The stick starts like the installed system ([how it's sealed](../docs/security.md#how-its-sealed)):
shim, systemd-boot, then one signed UKI. `secureboot.sh` repacks the finished ISO to add them, plus
two certificates to enroll: `installer.cer` to start the stick, `MOK.cer` for the installed system.
Without `keys/installer.key` the ISO is unsigned and needs Secure Boot off.

The stick has its own key (`just installer::key`) because it logs in root by itself. Signed with the
system's key, it could unlock a disk enrolled in the TPM without a PIN (tested in a VM,
[details](../docs/upstream-notes.md#a-tpm-bound-to-pcr-7-unlocks-for-any-image-signed-with-the-same-key)).
ISOs built before 2026-12-13 are signed with `MOK.key`: don't keep them.

## Tested

- **Three computers**, all encrypted: installs with Secure Boot off, and from the signed stick with
  it on; one over Wi-Fi; `secureboot-enroll` afterwards; `bootc upgrade`, and `bootc switch` between
  flavors.
- **VMs**: installs from both registries, with and without encryption; a missing image is refused;
  Secure Boot with Fedora's OVMF (Arch's lacks Microsoft's keys, so `just installer::vm` runs with
  Secure Boot off); TPM unlock with a PIN, including wrong PINs and lockout; the stick can't unlock
  an enrolled disk.

## Encryption

If you choose encryption, you set a passphrase (LUKS2), asked for at every boot. After `tpm-enroll`,
a PIN unlocks the disk instead ([why a PIN](../docs/security.md#encryption)), and the passphrase still works.

How the initramfs finds the encrypted root depends on the image:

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
  LUKS2 header, so TRIM works at the end of the install and in the installed system's weekly
  `fstrim.timer`. The trim at the end stops after a minute, because some SSDs take far longer;
  `fstrim.timer` finishes it later. Check with `sudo fstrim -v /sysroot`.
- **The live system runs systemd-timesyncd**, and the installer waits up to 15 s for the clock
  after the network is up: HTTPS to ghcr.io fails on a clock that's far off (a flat CMOS battery).
- **ext4 with `-O verity`**: composefs uses fs-verity.
- **The hostname goes in the deployment's own `/etc`** (`/mnt/state/deploy/<id>/etc`), the one
  the system boots with. `/mnt/etc` is never used.
