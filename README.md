<p align="center">
  <img src="docs/logo.svg" width="200" alt="bootc-arch logo: a seal shaped like a mountain peak, in a shipping container">
</p>

# bootc-arch

An atomic, immutable Arch Linux desktop as a bootable container
([bootc](https://github.com/bootc-dev/bootc)), built to be forked and made your own. The whole OS is
one signed image, built from a few small scripts, and a machine updates by pulling the next build.
If you know Universal Blue, it's the same idea on Arch.

- **Sealed**: one signed file (a UKI) holds the kernel and initramfs and covers all of `/usr`. With
  Secure Boot on, they boot exactly as they were built.
- **Encrypted**: the installer sets up LUKS2, and the TPM can unlock it with a PIN.
- **Signed updates**: an update only installs if it's signed with this repo's key.

## How it fits together

```text
settings.env       your values: image name, registry, locale, keyboard
base/              every image: kernel, drivers, CLI tools
flavors/<name>/    one desktop and its apps
finish/            services, initramfs, cleanup
      ↓  just build, rechunk, push
<registry>/bootc-arch-<name>    signed image, ready for bootc upgrade
```

One base, several flavors:

- `kde`: minimal Plasma with Plasma Login Manager
- `gnome`: minimal GNOME with GDM. Dash to Dock and Blur My Shell are included, but off until you
  turn them on in Extensions
- `niri`: the niri scrolling-tiling compositor with greetd, waybar, fuzzel and alacritty
  ([details](flavors/niri/README.md))

They all include [bootfetch](https://github.com/sleepyoh/bootfetch), my fetch tool for this image. It
shows which build you're running and whether it's sealed.

## Using it

This is my personal setup, in daily use on several computers at home. The package lists are what I
use, and they change when my needs do. So rather than relying on my images, fork the repo and
[make it yours](#make-it-yours).

I can't offer install help or take feature requests, but if you're building your own image from this
and get stuck, you're welcome to open an issue. I'll answer when I can.

## Install

1. Get the ISO and write it to a USB stick. UEFI only.
   - **My images:** download it from the
     [`installer` release](https://github.com/sleepyoh/bootc-arch/releases/tag/installer).
   - **Your fork:** make your own keys first ([make it yours](#make-it-yours)), then build it with
     `just installer::iso`.
2. Boot it. With Secure Boot on, enroll the keys from the stick the first time
   ([steps](docs/security.md#secure-boot)).
3. Pick the flavor, the disk and a passphrase. It installs only signed images.
4. On first boot, the console asks for a username and password. That user has `sudo`.

Optional: run `tpm-enroll` to unlock the disk with a PIN instead of the passphrase
([why a PIN](docs/security.md#encryption)). More in the [installer README](installer/README.md).

## Updates

```shell
sudo bootc upgrade    # pulls the next build, starts on the next restart
```

Images are built daily and signed: `ghcr.io/sleepyoh/bootc-arch-<flavor>`, tagged `latest` and
`YYYYMMDD`. To stay on an older build, `bootc switch` to its date tag (no updates until you switch
back to `latest`).

## Build it yourself

Needs `just` and `podman`. The disk image step uses `sudo`, and running it in a VM also needs QEMU
and `systemd-vmspawn`.

```shell
just build gnome         # build a flavor
just disk-image gnome    # install it to bootable.img
just run-vm              # boot it in a VM (or: just qcow2 for GNOME Boxes)
just ssh                 # root shell in the VM
```

Leave the flavor out to use `DEFAULT_FLAVOR` from `settings.env`. To publish to your own registry,
set `REGISTRY` in `settings.env`, then `just rechunk <flavor>` and `just push <flavor>`.

## Make it yours

Start with `settings.env`, then the package lists. Before your builds go on real machines, make
your own keys ([how](docs/security.md#your-own-keys)): with mine left in, your machines refuse your
images.

## Docs

- [Structure](docs/structure.md): which file does what, and where to add packages, apps and flavors
- [Security](docs/security.md): Secure Boot, sealing, encryption, signed updates and keys
- [Installer](installer/README.md): how the installer works
- [Upstream notes](docs/upstream-notes.md): bugs, workarounds and lessons from building bootc + UKI on Arch

## Credits

This started from the [Universal Blue image template](https://github.com/ublue-os/image-template),
which got me into building my own images. The Arch parts are based on
[bootcrew/mono](https://github.com/bootcrew/mono) (Copyright 2025 tulilirockz). Both are under the
Apache License 2.0, and both have been changed a lot here. Built on
[bootc](https://github.com/bootc-dev/bootc).

Licensed under the Apache License 2.0.
