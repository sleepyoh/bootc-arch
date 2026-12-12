# bootc-arch

**A sealed, custom Arch Linux bootc image, with an installer that supports encryption.**

Sealed: the kernel, the initramfs and a digest of the whole OS are signed together as one file
(a UKI), so with Secure Boot on, the machine only boots the system exactly as it was built.

An Arch Linux [bootc](https://github.com/bootc-dev/bootc) image: the whole OS is built as a
container image from a few small scripts, and a machine updates by pulling the next build
(`bootc upgrade`). Based on the [bootcrew](https://github.com/bootcrew/mono) Arch image: bootc
built from git, a dracut initramfs, and the composefs backend with systemd-boot.

One base, several flavors. Each flavor adds its own desktop and apps:

- `kde`: minimal, hand-picked Plasma with Plasma Login Manager
- `gnome`: minimal, hand-picked GNOME with GDM, plus Dash to Dock and Blur My Shell
- `niri`: the niri scrolling-tiling compositor with greetd, waybar, fuzzel and alacritty

It's my personal image, so the package lists are what I use. It's built to be easy to change.
Still experimental.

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
6. **Secure Boot key**: `just secureboot-key` makes your own (see [Secure Boot](#secure-boot)).

## Layout

| Folder | What it does |
|---|---|
| `base/` | Every flavor: pacman setup, kernel and firmware, audio, network, AMD and Intel graphics, CLI tools, then the language, keyboard, console font, timezone and registry from `settings.env` |
| `flavors/` | One folder per flavor: its desktop, login screen and apps |
| `apps/` | Apps from outside the Arch repos: upstream releases (PCSX2, Mindustry), my own apps built from their git repos, and one AUR package (obs-vkcapture). Only run if a flavor's `02apps.sh` lists them |
| `finish/` | Always last: services, initramfs, Secure Boot (shim and signing), cleanup and the `/var` layout bootc needs |
| `system_files/` | Files copied into the image as they are |
| `Containerfile.uki` | A second build after rechunking: the signed UKI (see [Secure Boot](#secure-boot)) |
| `patches/bootc/` | Fixes applied to bootc's source before it's built, until upstream has them (its README lists them) |

The files in `system_files/` each explain themselves at the top. The ones that matter most:

| File | Why it's there |
|---|---|
| `usr/libexec/first-user` (+ `first-user.service`) | Asks for a username and password on the console at first boot, before the login screen |
| `usr/lib/systemd/system-generators/esp-automount` | Mounts the EFI partition at `/boot` when the root is encrypted (systemd's own doesn't), so `bootctl` and `secureboot-enroll` work |
| `usr/lib/dracut/modules.d/99wait-for-passphrase/` | The initramfs waits at the disk passphrase prompt as long as it takes, instead of failing after 90 s |
| `usr/lib/bootc/kargs.d/10-rw.toml` | `rw` on the kernel command line, the only option a UKI's command line needs here |
| `usr/libexec/install-shim`, `usr/bin/secureboot-enroll` | Put shim on the EFI partition, and enroll the key on a machine installed with Secure Boot off |
| `usr/lib/systemd/system/systemd-sysusers.service.d/` | Creates system users from new packages on every boot, also after `bootc upgrade` |
| `etc/tmpfiles.d/` | Stop systemd from trying to create `/home`, `/srv`, `/root` as folders: here they're links into `/var` |

Scripts run by number within each folder, so a new numbered script needs no other change.
Everything is installed at build time: nothing on the running system updates itself.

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

## Install

Download the ISO from the
[`installer` release](https://github.com/sleepyoh/bootc-arch/releases/tag/installer), or build
your own with `just installer::iso`, and write it to a USB stick. It boots into a small text
installer: pick the flavor, the disk and whether to encrypt it, and it downloads and installs the
image. See [installer/README.md](installer/README.md).

UEFI only. Secure Boot can stay on, see below.

### Secure Boot

Fedora's shim, signed by Microsoft, starts systemd-boot, which starts a Unified Kernel Image
(UKI): the kernel, initramfs and kernel command line in one file. The command line holds the
image's composefs digest, so every file in `/usr` is checked too: a "sealed" image. systemd-boot
and the UKI are signed with this repo's key (certificate `secureboot/MOK.crt`), which shim trusts
once it's enrolled in its list (MOK). That's once per computer:

- **From the USB stick**: on its first boot shim says "Verification failed" and opens MokManager.
  Pick *Enroll key from disk*, the stick, `MOK.cer`, *Continue*, *Yes*, *Reboot*. The installed
  system is signed with the same key, so that's all.
- **On a system installed with Secure Boot off**: `bootc upgrade` to a signed build and restart
  (so it runs the UKI), then run `secureboot-enroll`. It puts shim on the EFI partition and asks
  for a one-time password. Restart, choose *Enroll MOK* in MokManager and type it, then turn
  Secure Boot on in the firmware settings. A system installed with an older build (separate kernel
  and initramfs) can only make that upgrade once it runs a build with the bootc fix in
  `patches/bootc/`.

The UKI is made after rechunking (`just uki`, `Containerfile.uki`; `just rechunk` runs it at its
end), because rechunking changes the files' modification times, which the digest covers. Its
command line is the same on every computer: the initramfs finds the root partition by its type
and asks for the passphrase if it's encrypted.

TPM: the initramfs can unlock an encrypted disk with the TPM, but nothing here sets that up.
Enrolling a TPM key (with systemd's own tools) is up to you, on your own machine; the passphrase
stays as the fallback.

In a fork, `just secureboot-key` makes your own key pair. Commit `secureboot/MOK.crt`, keep a copy
of `secureboot/MOK.key` somewhere safe (it's gitignored), and put it in the `MOK_KEY` repository
secret for the GitHub builds. Without the key, builds are unsigned, have no UKI (the kernel and
initramfs stay separate) and need Secure Boot off.

### First boot

The console asks for a username and password, then the login screen starts. That user can use
`sudo` (wheel); root stays locked.

### Updates

An installed system tracks `<IMAGE_NAME>-<flavor>:latest` in the registry picked in the
installer. `sudo bootc upgrade` pulls the next build and boots it on the next restart.

To publish your own builds, set `REGISTRY` (and `REGISTRY_INSECURE` for a plain-HTTP one) in
`settings.env`, then:

```shell
just build <flavor>
just rechunk <flavor>    # small layers, so updates download less; then the UKI
just push <flavor>       # <REGISTRY>/<IMAGE_NAME>-<flavor> as latest and today's date (YYYYMMDD)
```

A dated tag lets you pin an older build with `bootc switch`. It then gets no updates until you
switch back to `latest`.

### Prebuilt images

`.github/workflows/build.yml` builds every flavor daily (the list is in its `matrix`), pushes them
to ghcr.io and signs them with cosign. `cosign.pub` is the public key:

```shell
cosign verify --key cosign.pub ghcr.io/sleepyoh/bootc-arch-kde:latest
```

In a fork, run `cosign generate-key-pair` (no password), commit your `cosign.pub` and put the
private key in the `SIGNING_SECRET` repository secret.

## Credits

Built on [bootcrew/mono](https://github.com/bootcrew/mono) and
[bootc](https://github.com/bootc-dev/bootc). Licensed under the Apache License 2.0.
