# bootc-arch

An Arch Linux [bootc](https://github.com/bootc-dev/bootc) image: the whole OS is a container image
built from a few small scripts, and a machine updates by pulling the next build. Based on the
[bootcrew](https://github.com/bootcrew/mono) Arch image.

- **Sealed**: with Secure Boot on, the kernel, initramfs and `/usr` boot exactly as they were built.
- **Encrypted**: the installer sets up LUKS2, and the TPM can unlock it with a PIN.
- **Signed updates**: machines only accept images signed with this repo's key.

One base, several flavors:

- `kde`: minimal Plasma with Plasma Login Manager
- `gnome`: minimal GNOME with GDM, Dash to Dock and Blur My Shell
- `niri`: the niri scrolling-tiling compositor with greetd, waybar, fuzzel and alacritty
  ([details](flavors/niri/README.md))

It's my personal image for my own computers: the package lists are what I use, and it changes
whenever I like. It's built to be easy to change, so fork it if it's useful to you. Still
experimental.

No support: I don't help with installs or take feature requests. If you're building your own image
from this and have a question, open an issue and I may answer.

## Install

How I install my machines. For your own builds, make your own keys first
([make it yours](#make-it-yours)).

1. Download the ISO from the
   [`installer` release](https://github.com/sleepyoh/bootc-arch/releases/tag/installer) and write it
   to a USB stick. UEFI only.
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

Needs `just` and `podman`. The disk image step uses `sudo`.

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

## Credits

Built on [bootcrew/mono](https://github.com/bootcrew/mono) and
[bootc](https://github.com/bootc-dev/bootc). Licensed under the Apache License 2.0.
