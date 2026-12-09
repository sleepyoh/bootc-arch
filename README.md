# bootc-arch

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
just build <flavor>         # a folder in flavors/, e.g. just build gnome
just disk-image <flavor>    # install it to bootable.img
just run-vm                 # boot it with systemd-vmspawn (UEFI), or: just qcow2 for GNOME Boxes
just ssh                    # root shell in the running VM
```

`<flavor>` is the name of a folder in `flavors/`. Leave it out to use `DEFAULT_FLAVOR` from
`settings.env`; this works for every command that takes a flavor. Images are named
`<IMAGE_NAME>-<flavor>`, for example `bootc-arch-kde`.

## Install

Download the ISO from the
[`installer` release](https://github.com/sleepyoh/bootc-arch/releases/tag/installer), or build
your own with `just installer::iso`, and write it to a USB stick. It boots into a small text
installer: pick the flavor, the disk and whether to encrypt it, and it downloads and installs the
image. See [installer/README.md](installer/README.md).

UEFI only, with Secure Boot off: systemd-boot in the image is unsigned.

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
just rechunk <flavor>    # splits the image into small layers, so updates download less
just push <flavor>       # pushes <REGISTRY>/<IMAGE_NAME>-<flavor> as latest and today's date (YYYYMMDD)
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
