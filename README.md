# bootc-arch

An Arch Linux [bootc](https://github.com/bootc-dev/bootc) image: the whole OS is built as a
container image from a few small scripts, and a machine updates by pulling the next build
(`bootc upgrade`). Based on the [bootcrew](https://github.com/bootcrew/mono) Arch image: bootc
built from git, a dracut initramfs, and the composefs backend with systemd-boot.

**Sealed, with an installer that supports encryption.** In signed builds the kernel, the initramfs
and a digest of the whole OS are signed together as one file, so with Secure Boot on, the machine
only boots the system exactly as it was built ([how](#how-its-sealed)).

One base, several flavors. Each flavor adds its own desktop and apps:

- `kde`: minimal, hand-picked Plasma with Plasma Login Manager
- `gnome`: minimal, hand-picked GNOME with GDM, plus Dash to Dock and Blur My Shell
- `niri`: the niri scrolling-tiling compositor with greetd, waybar, fuzzel and alacritty
  ([flavors/niri](flavors/niri/README.md))

It's my personal image, so the package lists are what I use. It's built to be easy to change.
Still experimental.

## Install

Download the ISO from the
[`installer` release](https://github.com/sleepyoh/bootc-arch/releases/tag/installer), or build
your own with `just installer::iso`, and write it to a USB stick. It boots into a small text
installer: pick the flavor, the disk and whether to encrypt it, and it downloads and installs the
image. It only installs signed builds, and checks that before it touches the disk. UEFI only.
Details in [installer/README.md](installer/README.md).

### Secure Boot

Signed builds (the published ISO and images) work with Secure Boot on. Their boot files are signed
with this repo's own key, which the computer has to trust once (shim's key list, MOK). Enrolling
it means your computer trusts whatever that key signs: in a fork, use your own key
([Make it yours](#make-it-yours)).

- **From the USB stick**: on its first boot shim says "Verification failed" and opens MokManager.
  Pick *Enroll key from disk*, the stick, `installer.cer`, *Continue*, *Yes*, then *Enroll key from
  disk* again for `MOK.cer`, and *Reboot*. The stick has its own key, `installer.cer`; `MOK.cer` is
  the installed system's ([Encryption](#encryption) says why they differ).
- **On a system installed from a signed build with Secure Boot off**: run `secureboot-enroll`. It
  asks for a one-time password. Restart, choose *Enroll MOK* in MokManager and type it, then turn
  Secure Boot on in the firmware settings.

Unsigned builds (a fork without a key) need Secure Boot off. They have no UKI: they boot a plain
kernel and initramfs from Type 1 boot entries. bootc can't move an installed system between the two
kinds: a `bootc upgrade` or `bootc switch` from an unsigned to a signed build (or back) stops with
"Conflicting boot types" and leaves bootc stuck until the boot entries are fixed by hand. To go from
unsigned to signed, reinstall. (This repo used to carry a bootc patch that allowed the move:
[patches/bootc/README.md](patches/bootc/README.md).)

### Encryption

The installer can encrypt the disk with a passphrase (LUKS2), asked for at every boot.

Optionally the TPM can unlock it with a short PIN instead: run `tpm-enroll` on the installed
system (Secure Boot must be on). The PIN is asked at boot in place of the passphrase, and the TPM
only releases the key for it while the firmware (PCR 0) and the Secure Boot state and keys (PCR 7)
are unchanged. After a firmware update or a Secure Boot change the passphrase is asked again; type
it and run `tpm-enroll` again. `tpm-enroll --remove` undoes it, and the passphrase always stays as
the fallback.

Why a PIN, and not letting the TPM unlock the disk by itself: PCR 7 records which certificate
approved the boot, not which build booted, so every image signed with this repo's key gives the
same PCR 0 and 7. Anyone can `bootc install` a public image onto a USB stick (no key needed), and
the computer boots it with Secure Boot on. It's their own system, so they have root, and the TPM
then unlocked the disk for them (tested in a VM). The PIN stops that: the TPM wants it too, and
after a few wrong tries it locks out for a while (the passphrase still works then). So the PIN
can be short. The passphrase can't: anyone with a copy of the disk can guess it offline, as fast as
their hardware allows, so make it long. Type the PIN with the console keyboard layout in mind;
digits are the safest. Letting the TPM unlock without a PIN safely needs a signed policy (PCR 11)
that only releases the key to our own initramfs; that's not done here. Enrolled with an older
`tpm-enroll`, without a PIN? Run it again: it replaces the old TPM key.

The installer stick is signed with a key of its own: it logs in root by itself, and with the
system's key it would measure the same Secure Boot state.

### First boot

The console asks for a username and password, then the login screen starts. That user can use
`sudo` (wheel); root stays locked.

### Updates

An installed system tracks `<IMAGE_NAME>-<flavor>:latest` in the registry picked in the
installer. `sudo bootc upgrade` pulls the next build and boots it on the next restart. A dated
tag (`YYYYMMDD`) lets you pin an older build with `bootc switch`; it then gets no updates until
you switch back to `latest`.

Updates must be signed. podman and bootc only accept this project's images when they're signed
with the key in `cosign.pub`: every image in the home registry (`REGISTRY`), and the flavors'
repositories on ghcr.io. An unsigned or tampered image is refused before anything is downloaded,
and the installer checks the same. Other images and registries are accepted as before. The
rules are in `/etc/containers/policy.json`; editing it there unblocks a machine if the key is
ever replaced.

## Prebuilt images

`.github/workflows/build.yml` builds every flavor daily (the list is in its `matrix`), pushes them
to ghcr.io and signs them with cosign. `cosign.pub` is the public key:

```shell
cosign verify --key cosign.pub ghcr.io/sleepyoh/bootc-arch-kde:latest
```

## Make it yours

1. **`settings.env`**: the image name, the registry installs update from, language, keyboard,
   console font and timezone. The Justfile and the build scripts both read it.
2. **Packages**: `base/03cli.sh` for every flavor, `flavors/<name>/01desktop.sh` for the desktop,
   `flavors/<name>/02apps.sh` for graphical apps and which scripts from `apps/` to run.
3. **A new flavor**: copy `flavors/template/` to `flavors/<name>/` and fill it in.
4. **Config files**: `system_files/` mirrors the filesystem root and is copied into the image.
5. **My own apps** in `apps/` (Stresser, blacksail, Cryo Shade, drydock) are built from their
   GitHub repos. Keep or drop them in your flavor's `02apps.sh`. drydock, the update app, only
   works with my setup: it reads the registry over plain HTTP (not ghcr.io) and starts builds on my
   build server. Leave it out.
6. **Secure Boot key**: `just secureboot-key` makes your own pair. Commit `secureboot/MOK.crt`,
   keep a copy of `secureboot/MOK.key` somewhere safe (it's gitignored), and put it in the
   `MOK_KEY` repository secret for the GitHub builds. Without it, builds are unsigned. If the key is
   ever lost or replaced, every computer has to enroll the new one, and `tpm-enroll` has to be run
   again. The installer stick needs a second pair: `just installer::key` makes
   `secureboot/installer.key` (secret `INSTALLER_KEY`) and `installer.crt`. Never sign anything that
   gives a shell before login (the stick, a debug UKI) with `MOK.key`.
7. **Image signing**: `cosign generate-key-pair` (no password), commit your `cosign.pub` and put
   the private key in the `SIGNING_SECRET` repository secret. Keep `cosign.key` in the repo folder
   (it's gitignored) wherever you run `just push`. Do this before your first build: images and
   the installer trust only the key in `cosign.pub`, so with mine left in place your systems would
   refuse your own updates.

### Which keys you need

None, to build and try an image. The keys add signing, and each step checks for its key and says
what it skipped:

| Key (GitHub secret) | Without it |
|---|---|
| `secureboot/MOK.key` (`MOK_KEY`) | The image builds unsigned: no shim, no UKI, the kernel and initramfs stay separate files. It installs and runs normally with Secure Boot off |
| `secureboot/installer.key` (`INSTALLER_KEY`) | The ISO builds unsigned and boots with Secure Boot off |
| `cosign.key` (`SIGNING_SECRET`) | `just push` pushes the image unsigned. But every image still has the rule that updates must be signed with the key in `cosign.pub`, and so has the installer. With my `cosign.pub` left in place, your installed systems and your installer refuse your unsigned images: make your own pair (step 7) before you install anything |

So a fork can start with just `settings.env` and `just build`, add `MOK.key` for Secure Boot, and
must have its own cosign pair before its images go on real machines.

## Build and test in a VM

Needs `just` and `podman`. The disk image steps use `sudo`.

```shell
just build <flavor>         # e.g. just build gnome
just disk-image <flavor>    # install it to bootable.img
just run-vm                 # boot it with systemd-vmspawn (UEFI), or: just qcow2 for GNOME Boxes
just ssh                    # root shell in the running VM
```

`<flavor>` is a folder in `flavors/`. Every command that takes one uses `DEFAULT_FLAVOR` from
`settings.env` when it's left out. Images are named `<IMAGE_NAME>-<flavor>`, e.g. `bootc-arch-kde`.

To publish your own builds, set `REGISTRY` (and `REGISTRY_INSECURE` for a plain-HTTP one) in
`settings.env`, then:

```shell
just build <flavor>
just rechunk <flavor>    # small layers, so updates download less; then the signed UKI
just push <flavor>       # <REGISTRY>/<IMAGE_NAME>-<flavor> as latest and today's date (YYYYMMDD), signed with cosign.key
```

## Layout

| Path | What it does |
|---|---|
| `settings.env` | Your values: image name, registry, language, keyboard, timezone |
| `Containerfile` | Builds bootc (with `patches/bootc/`), then the image: runs the scripts below |
| `base/` | Every flavor: pacman setup, kernel and firmware, audio, network, AMD and Intel graphics, CLI tools, then the language, keyboard, console font, timezone and registry from `settings.env`, and the rule that updates must be signed |
| `flavors/` | One folder per flavor: its desktop, login screen and apps |
| `apps/` | Apps from outside the Arch repos: upstream releases (PCSX2, Mindustry), my own apps built from their git repos, and one AUR package (obs-vkcapture). Only run if a flavor's `02apps.sh` lists them |
| `finish/` | Always last: services, initramfs, Secure Boot (shim and signing), cleanup and the `/var` layout bootc needs |
| `system_files/` | Files copied into the image as they are (below) |
| `Containerfile.uki` | A second build after rechunking: the signed UKI ([how it's sealed](#how-its-sealed)) |
| `patches/bootc/` | Fixes applied to bootc's source before it's built, until upstream has them (none right now; its README lists them) |
| `secureboot/` | The Secure Boot certificates, the system's (`MOK.crt`) and the installer stick's (`installer.crt`); the private keys stay out of git |
| `installer/` | The installer ISO ([its README](installer/README.md)) |
| `.github/workflows/` | Daily image builds to ghcr.io, and the ISO release |

Scripts run by number within each folder, so a new numbered script needs no other change.
Everything is installed at build time: nothing on the running system updates itself.

The files in `system_files/` each explain themselves at the top. The ones that matter most:

| File | Why it's there |
|---|---|
| `usr/libexec/first-user` (+ `first-user.service`) | Asks for a username and password on the console at first boot, before the login screen |
| `usr/lib/systemd/system-generators/esp-automount` | Mounts the EFI partition at `/boot` when the root is encrypted (systemd's own doesn't), so `bootctl` and `secureboot-enroll` work |
| `usr/lib/dracut/modules.d/99wait-for-passphrase/` | The initramfs waits at the disk passphrase prompt as long as it takes, instead of failing after 90 s |
| `usr/lib/bootc/kargs.d/10-rw.toml` | `rw` on the kernel command line, the only option a UKI's command line needs here |
| `usr/libexec/install-shim`, `usr/bin/secureboot-enroll` | Put shim on the EFI partition, and enroll the key on a machine installed with Secure Boot off |
| `usr/bin/tpm-enroll` | Optional: lets the TPM unlock the encrypted disk with a PIN, or `--remove` it again |
| `usr/lib/systemd/system/systemd-sysusers.service.d/` | Creates system users from new packages on every boot, also after `bootc upgrade` |
| `etc/tmpfiles.d/` | Stop systemd from trying to create `/home`, `/srv`, `/root` as folders: here they're links into `/var` |

## How it's sealed

The firmware starts Fedora's shim, signed by Microsoft. shim starts systemd-boot, which starts a
Unified Kernel Image (UKI): the kernel, initramfs and kernel command line in one file. The command
line holds the image's composefs digest, so every file in `/usr` is checked against it too.
systemd-boot and the UKI are signed with this repo's key (`secureboot/MOK.crt`), which shim trusts
once it's enrolled. The kernel isn't signed on its own: it would accept any initramfs and command
line (`finish/03secureboot.sh` explains).

The UKI is made after rechunking (`just uki`, `Containerfile.uki`; `just rechunk` runs it at its
end), because rechunking changes the files' modification times, which the digest covers. Its
command line is the same on every computer: the initramfs finds the root partition by its type
and asks for the passphrase if it's encrypted. Unsigned builds have no UKI: the kernel and
initramfs stay separate.

## Credits

Built on [bootcrew/mono](https://github.com/bootcrew/mono) and
[bootc](https://github.com/bootc-dev/bootc). Licensed under the Apache License 2.0.
