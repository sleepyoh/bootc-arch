# Security

Four parts, each small:

| Part | What it does |
|---|---|
| Secure Boot | The system's boot files only start when signed with this repo's key |
| Sealed image | The signature also covers the initramfs, the kernel command line and all of `/usr` |
| LUKS + TPM with PIN | The disk is useless without the passphrase, or the TPM plus the PIN |
| Signed updates | bootc only accepts images signed with this repo's key |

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
- **On a system installed with Secure Boot off**: run `secureboot-enroll` and choose a one-time
  password. Restart and press a key when the blue MokManager screen appears: it waits only 10
  seconds. Choose *Enroll MOK*, type the password, then turn Secure Boot on.

The stick has its own key (`installer.cer`) because it logs in root by itself: signed with the
system's key, it could be used to unlock enrolled disks.

Secure Boot doesn't stop other systems from starting. The firmware starts any Microsoft-signed
loader (other distributions' shims), and Fedora's shim also starts anything Fedora signs. When a
check fails, MokManager lets anyone at the keyboard enroll a key from a disk. All of these change
what the TPM measures, so it won't unlock the disk for them ([encryption](#encryption)).

Unsigned builds (a fork without a key) need Secure Boot off and boot a plain kernel and initramfs.
bootc can't move an installed system between unsigned and signed builds ("Conflicting boot types"):
reinstall instead.

## How it's sealed

The firmware starts Fedora's Microsoft-signed shim, shim starts systemd-boot, and systemd-boot starts
a Unified Kernel Image (UKI): kernel, initramfs and command line in one signed file. The command line
holds the image's composefs digest, so every file in `/usr` is checked against it.

The kernel is never signed on its own: it would accept any initramfs and command line
(`keys/sign.sh` explains).

The signing key only reaches the two steps that sign: systemd-boot (the `sign` stage in the
`Containerfile`) and the UKI (`Containerfile.uki`). The rest of the build runs outside code as root
(AUR packages, upstream releases) and never sees the key.

- **Stops:** code that grabs secrets while the build runs.
- **Doesn't stop:** code that leaves something in the image, like a pacman hook or a changed
  program. Both signing steps run the image's own programs, so it could take the key there.
- **Doesn't stop:** a compromised build. What it puts in systemd-boot or the initramfs gets signed,
  and stays valid on every machine that trusts the key, even after a clean build.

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

bootc only takes images from a registry when they're signed with the key in `keys/cosign.pub`,
whether you upgrade or switch. Anything else is refused before download, and the installer checks
the same. podman and toolbox can still pull any other image.

- **Stops:** a changed image in the registry, and switching to a wrong image by mistake.
- **Doesn't stop:** someone with root on the machine, who can change the rules.

Installing is the exception: podman downloads the image and checks its signature, then bootc installs
that local copy without checking again. So bootc also accepts an image from root's local podman
storage, but only when told to with `--transport containers-storage`.

bootc's rules are in `/usr/share/containers/bootc-policy.json`, part of the sealed image, and
`/usr/bin/bootc` is a small wrapper that makes bootc use them (`base/05bootc.sh`). podman has its own
in `policy.json` next to it.

**If the key is ever replaced**, installed machines still expect the old one. Copy the new public key
to each machine and use it for one update (with your `IMAGE_NAME` for `bootc-arch`):

```shell
sed "s|/usr/share/pki/containers/bootc-arch.pub|$PWD/cosign.pub|" \
    /usr/share/containers/bootc-policy.json > new-key.json
sudo CONTAINERS_POLICY_JSON="$PWD/new-key.json" bootc upgrade
```

After a restart the new key is part of the image, and a normal `bootc upgrade` works again.

Check a prebuilt image yourself (the signatures aren't in cosign's public transparency log, hence
the last option):

```shell
cosign verify --key keys/cosign.pub --insecure-ignore-tlog=true ghcr.io/sleepyoh/bootc-arch-kde:latest
```

## Your own keys

You need no keys to build and try an image. This is what each one is for:

| Key (GitHub secret) | Make it | Without it |
|---|---|---|
| `keys/MOK.key` (`MOK_KEY`) | `just secureboot-key` | Unsigned image: no UKI, needs Secure Boot off |
| `keys/installer.key` (`INSTALLER_KEY`) | `just installer::key` | Unsigned ISO, needs Secure Boot off |
| `keys/cosign.key` (`SIGNING_SECRET`) | `cosign generate-key-pair` in `keys/` (no password) | `just push` pushes unsigned, and your machines refuse it. The GitHub build fails before it updates `latest` |

- All keys live in `keys/`. Commit the public halves (`MOK.crt`, `installer.crt`, `cosign.pub`);
  the private keys are gitignored. Keep copies somewhere safe.
- **Make your own cosign pair before installing anything.** With my `cosign.pub` left in, your
  systems and installer refuse your own images.
- Losing `MOK.key` means a new one, enrolled again on every computer, and `tpm-enroll` again.
- Never sign anything that gives a shell before login (the stick, a debug UKI) with `MOK.key`.
