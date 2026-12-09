# bootc-arch

An Arch Linux [bootc](https://github.com/bootc-dev/bootc) image: the whole OS is built as a
container image from a few small scripts, and a machine updates by pulling the next build
(`bootc upgrade`). Based on the [bootcrew](https://github.com/bootcrew/mono) Arch image: bootc
built from git, a dracut initramfs, and the composefs backend with systemd-boot.

One base, several flavors. Each flavor adds its own desktop and apps:

- `kde`: minimal, hand-picked Plasma with Plasma Login Manager
- `gnome`: minimal, hand-picked GNOME with GDM, plus Dash to Dock and Blur My Shell
- `niri`: the niri scrolling-tiling compositor with greetd, waybar, fuzzel and alacritty (Arch repo packages only)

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
   works with my setup: it reads my local registry and my build server. Leave it out.

## Layout

| Folder | What it does |
|---|---|
| `base/` | Every flavor: pacman setup, kernel and firmware, audio, network, AMD and Intel graphics, CLI tools, then the language, keyboard, console font, timezone and registry from `settings.env` |
| `flavors/` | One folder per flavor: its desktop, login screen and apps |
| `apps/` | Apps from outside the Arch repos: upstream releases (PCSX2, Mindustry), my own apps built from their git repos, and one AUR package (obs-vkcapture). Only run if a flavor's `02apps.sh` lists them |
| `finish/` | Always last: services, initramfs, cleanup and the `/var` layout bootc needs |
| `system_files/` | Files copied into the image as they are |

Scripts run by number within each folder, so a new numbered script needs no other change.
Everything is installed at build time: nothing on the running system updates itself.

## Build and test in a VM

Needs `just` and `podman`. The disk image steps use `sudo`.

```shell
just build            # the default flavor from settings.env, or: just build gnome
just disk-image       # install it to bootable.img (or: just disk-image gnome)
just run-vm           # boot it with systemd-vmspawn (UEFI), or: just qcow2 for GNOME Boxes
just ssh              # root shell in the running VM
```

Images are named `<IMAGE_NAME>-<flavor>`, for example `bootc-arch-kde`.

## Install

UEFI only, with Secure Boot off: systemd-boot in the image is unsigned.

### From a USB stick

This is the normal way. Download the ISO from the
[`installer` release](https://github.com/sleepyoh/bootc-arch/releases/tag/installer), or build
your own with `just installer::iso`, and write it to a USB stick. It boots into a small text
installer: pick the flavor, the disk and whether to encrypt it, and it downloads and installs the
image. See [installer/README.md](installer/README.md).

### From a disk image

The other way, without the installer. It installs an image you built yourself, unencrypted, and
overwrites the whole disk. Build an image file the exact size of the target disk
(`lsblk -bdno SIZE /dev/<disk>` gives the size in bytes), on a disk other than the one you're
installing to:

```shell
just build gnome
just install-image /path/to/disk.img <disk size in bytes> gnome
```

Then boot a live USB and write the file to the disk with `dd` (all of it, without `conv=sparse`).
The installed system updates from `<REGISTRY>` in `settings.env`, so later builds go there
(see Updates).

### First boot

The console asks for a username and password, then the login screen starts. That user can use
`sudo` (wheel); root stays locked.

### Updates

An installed system tracks `<IMAGE_NAME>-<flavor>:latest` in the registry it was installed from:
the one picked in the installer, or `<REGISTRY>` for a disk image. `sudo bootc upgrade` pulls the
next build and boots it on the next restart.

To publish your own builds, set `REGISTRY` (and `REGISTRY_INSECURE` for a plain-HTTP one) in
`settings.env`, then:

```shell
just build gnome
just rechunk gnome    # splits the image into small layers, so updates download less
just push gnome       # pushes <REGISTRY>/<IMAGE_NAME>-gnome as latest and today's date (YYYYMMDD)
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
