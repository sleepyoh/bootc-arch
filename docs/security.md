# Security

Four parts, each small:

| Part | What it does |
|---|---|
| Secure Boot | The system's boot files only start when signed with this repo's key |
| Sealed image | The signature also covers the initramfs, the kernel command line and all of `/usr` |
| LUKS + TPM with PIN | The disk is useless without the passphrase, or the TPM plus the PIN |
| Signed updates | Machines only take images signed with this repo's key |

**Not covered:**

- `/etc` and `/var` aren't sealed.
- An older signed image could be served as `latest`.
- **Two visits to the machine:** someone could show a fake prompt, catch the PIN and come back to
  use it.
- **One visit may be enough:** the boot partition isn't encrypted, and systemd reads credentials
  (small settings files) from it. Someone with access to the machine could use its TPM to seal one
  that systemd accepts, and get code run as root after your next unlock. This comes from systemd's
  documentation and source; we haven't tested it.

The PIN still protects a stolen disk.

## Secure Boot

Signed builds (the published ISO and images) work with Secure Boot on. Their boot files are signed
with this repo's own key, which a computer has to trust once (MOK). Trusting it means trusting
everything that key signs: in a fork, use [your own key](#your-own-keys).

- **From the USB stick**: on its first boot shim says "Verification failed" and opens MokManager.
  Pick *Enroll key from disk*, the stick, `installer.cer`, *Continue*, *Yes*. Do the same for
  `MOK.cer`, then *Reboot*.
- **On a system installed with Secure Boot off**: run `secureboot-enroll` and note the one-time
  password. Restart, choose *Enroll MOK* in MokManager and type it, then turn Secure Boot on.

The stick has its own key (`installer.cer`) because it logs in root by itself: signed with the
system's key, it could be used to unlock enrolled disks.

Secure Boot doesn't stop other systems from starting: the firmware starts any Microsoft-signed
loader (other distributions' shims), Fedora's shim also starts anything Fedora signs, and when a
check fails, MokManager lets anyone at the keyboard enroll a key from a disk. They all start with a
different PCR 7, so the TPM won't unlock the disk for them ([encryption](#encryption)).

Unsigned builds (a fork without a key) need Secure Boot off and boot a plain kernel and initramfs.
bootc can't move an installed system between unsigned and signed builds ("Conflicting boot types"):
reinstall instead.

## How it's sealed

The firmware starts Fedora's Microsoft-signed shim, shim starts systemd-boot, and systemd-boot starts
a Unified Kernel Image (UKI): kernel, initramfs and command line in one signed file. The command line
holds the image's composefs digest, so every file in `/usr` is checked against it.

The kernel is never signed on its own: it would accept any initramfs and command line
(`keys/sign.sh` explains).

The signing key only reaches two build steps: signing systemd-boot (the `sign` stage in the
`Containerfile`) and making the UKI (`Containerfile.uki`). The rest of the build runs code from
outside the Arch repos as root (AUR packages, upstream releases), and none of it sees the key.

- **Stops:** code in the build that grabs whatever secrets it finds while it runs.
- **Doesn't stop:** code that leaves something behind in the image (a pacman hook, a changed
  program) to grab the key later: both signing steps run the image's own programs. And whatever a
  compromised build puts in systemd-boot or the initramfs gets signed like the rest. Those files
  stay valid on every enrolled machine until a new key is enrolled, even after the next clean build
  replaces the image.

The UKI is made after rechunking (`just uki`, run at the end of `just rechunk`), because rechunking
changes file times, which the digest covers.

## Encryption

The installer can encrypt the disk with a passphrase (LUKS2). Make it long: anyone with a copy of the
disk can guess it offline.

Optionally the TPM unlocks it with a short PIN instead: run `tpm-enroll` (Secure Boot on). The TPM
only releases the key while the firmware (PCR 0) and Secure Boot state (PCR 7) are unchanged. After a
firmware update or a Secure Boot change, type the passphrase and run `tpm-enroll` again.
`tpm-enroll --remove` undoes it. The passphrase always works.

**Why a PIN?** PCR 7 records which key approved the boot, not what booted. Anyone can install a
public signed image on a USB stick, boot it on your computer with Secure Boot on, and have root. The
TPM would then unlock your disk for them (tested in a VM). With a PIN it won't, and it locks out
after a few wrong tries. Use digits: the PIN is typed with the console keyboard layout.

## Signed updates

podman and bootc only accept this project's images when they're signed with the key in `keys/cosign.pub`:
everything in the home registry (`REGISTRY`) and the flavors on ghcr.io. Unsigned or tampered images
are refused before download; the installer checks the same. Other images are unaffected. The rules
are in `/usr/share/containers/policy.json`, part of the sealed image. A machine's own
`/etc/containers/policy.json` overrides them, so normally there is none: if the key is ever
replaced, put a copy with the new key there, and delete it once the machine runs the new images.

Check a prebuilt image yourself (the signatures aren't in cosign's public transparency log, hence
the last option):

```shell
cosign verify --key keys/cosign.pub --insecure-ignore-tlog=true ghcr.io/sleepyoh/bootc-arch-kde:latest
```

## Your own keys

You need no keys to build and try an image. Each step checks for its key and says what it skipped.

| Key (GitHub secret) | Make it | Without it |
|---|---|---|
| `keys/MOK.key` (`MOK_KEY`) | `just secureboot-key` | Unsigned image: no UKI, needs Secure Boot off |
| `keys/installer.key` (`INSTALLER_KEY`) | `just installer::key` | Unsigned ISO, needs Secure Boot off |
| `keys/cosign.key` (`SIGNING_SECRET`) | `cosign generate-key-pair` in `keys/` (no password) | `just push` pushes unsigned, and your machines refuse it |

- All keys live in `keys/`. Commit the public halves (`MOK.crt`, `installer.crt`, `cosign.pub`);
  the private keys are gitignored. Keep copies somewhere safe.
- **Make your own cosign pair before installing anything.** With my `cosign.pub` left in, your
  systems and installer refuse your own images.
- Losing `MOK.key` means a new one, enrolled again on every computer, and `tpm-enroll` again.
- Never sign anything that gives a shell before login (the stick, a debug UKI) with `MOK.key`.
