# Structure

Which file does what, and where to change things.

## How a build runs

The `Containerfile` builds bootc from its newest release, then runs `build.sh` in an Arch
container. That copies `system_files/` into the image and runs the scripts in this order:

1. `base/`: every flavor
2. `flavors/<name>/`: the chosen flavor
3. `finish/`: always last

Scripts run by number within each folder, so a new numbered script needs no other change.
Everything is installed at build time: nothing on the running system updates itself.

Then a stage of its own adds what Secure Boot needs: shim, and systemd-boot signed with the key
(`keys/sign.sh`). The scripts above never get the key ([why](security.md#how-its-sealed)).

## Layout

| Path | What it does |
|---|---|
| `settings.env` | Your values: image name, registry, language, keyboard, timezone, and an optional private folder |
| `Containerfile` | Builds bootc, then the image, then signs systemd-boot in a stage of its own |
| `cosign-policy.sh` | The rule that our images must be signed with `keys/cosign.pub`, and the home registry over HTTP. Used by the image and the installer |
| `base/` | Every flavor: pacman, kernel, firmware, audio, network, AMD and Intel graphics, CLI tools, then the settings from `settings.env` and the rule that updates must be signed |
| `flavors/` | One folder per flavor: its desktop, login screen and apps |
| `apps/` | Apps from outside the Arch repos. Only run if a flavor's `02apps.sh` lists them |
| `finish/` | Services, initramfs, menu cleanup, then the `/var` layout bootc needs |
| `system_files/` | Files copied into the image as they are (below) |
| `.containerignore` | Keeps the private keys (`keys/*.key`) out of every build context: the build gets them as secrets |
| `Containerfile.uki` | Makes the signed UKI after rechunking ([how it's sealed](security.md#how-its-sealed)) |
| `keys/` | All the keys: Secure Boot (`MOK`, `installer`) and image signing (`cosign`), and `sign.sh`, which adds shim and the signed systemd-boot to the image. Only the public halves are in git |
| `installer/` | The installer ISO ([its README](../installer/README.md)) |
| `.github/workflows/` | Daily image builds to ghcr.io, and the ISO release |
| `docs/upstream-notes.md` | Bugs and lessons worth reporting to bootc, systemd and others |

## system_files

Each file explains itself at the top. The ones that matter most:

| File | Why it's there |
|---|---|
| `usr/libexec/first-user` (+ `first-user.service`) | Asks for a username and password on the console at first boot |
| `usr/lib/dracut/modules.d/99wait-for-passphrase/` | Waits at the disk passphrase prompt as long as it takes, instead of failing after 90 s |
| `usr/lib/bootc/kargs.d/10-rw.toml` | `rw`, the only kernel option needed |
| `usr/libexec/install-shim`, `usr/bin/secureboot-enroll` | Put shim on the EFI partition; enroll the key on a machine installed with Secure Boot off |
| `usr/bin/tpm-enroll` | Lets the TPM unlock the disk with a PIN, or `--remove` it again |
| `usr/lib/systemd/system/fstrim.service.d/` | The weekly TRIM covers every mounted disk, not only the ones in `/etc/fstab` |
| `usr/lib/systemd/system/systemd-sysusers.service.d/` | Creates system users from new packages on every boot |
| `etc/fastfetch/config.jsonc` | What `fastfetch` shows, with the image and its version. A user's own `~/.config/fastfetch/config.jsonc` wins |
| `etc/tmpfiles.d/` | Keeps systemd from creating `/home`, `/srv`, `/root` as folders: they're links into `/var` |

## Changing things

| To change | Edit |
|---|---|
| Name, registry, language, keyboard, timezone | `settings.env` |
| CLI tools for every flavor | `base/03cli.sh` |
| A flavor's desktop | `flavors/<name>/01desktop.sh` |
| A flavor's apps | `flavors/<name>/02apps.sh`, which also picks the scripts from `apps/` |
| Config files | `system_files/`, at their real path |
| Services | `systemctl enable` in `finish/01systemctl.sh` (every flavor) or the flavor's scripts. The build moves the links to `/usr`, so on an installed system `systemctl disable` can't switch them off: `systemctl mask` can |
| A new flavor | Copy a flavor's folder (`kde` is the most complete) to `flavors/<name>/` and change it |

An app that isn't in the Arch repos gets its own script in `apps/` that fetches the latest upstream
release (see `pcsx2.sh`) or builds it from source. One with a PKGBUILD needs one line: `apps/makepkg.sh`
builds and installs it (see `obsvkcapture.sh`).

My own apps aren't in this repo: they're in a private overlay that only my own builds get. The
public images on ghcr.io are built without it. `PRIVATE_DIR` in `settings.env` names a folder that
`just build` mounts read-only at `/private`, if the machine has it. `build.sh` then runs the
overlay's `flavors/<flavor>/*.sh` (the repo `<IMAGE_NAME>-private` in that folder) after the
flavor's own scripts. `apps/makepkg.sh` reads `https://github.com/<owner>/<repo>` from
`/private/<repo>` instead, so private repos build from local copies, with no token. Without the
folder, nothing changes: you can ignore all of this, or use it for your own private extras.
