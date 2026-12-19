# Notes for upstream

What building this image taught us that the projects it's built on may want to know: bugs, and
things worth a line in their docs. Not reported yet. Each item says what happened, what this repo
does about it, and what to ask.

Setup: Arch Linux, bootc 1.17.6 built from its release tag (no patches), composefs backend,
systemd-boot, a signed UKI with the composefs digest in its command line, Secure Boot through
Fedora's shim with our own MOK key, LUKS2 root on ext4, systemd 262, dracut 112, kernel 7.3.
Tested on laptops, a desktop and VMs, December 2026.

## bootc

### Sealed UKI refused because of sub-second modification times

- **Symptom:** every installed system refused a new image with "built with an incompatible
  composefs-rs version". The message points at a version mismatch. The real cause was a different
  composefs digest.
- **Cause:** `bootc container split-kernel-and-rootfs` moves the kernel and initramfs out of
  `/usr/lib/modules/<kver>/`, which leaves that folder and `/` with a modification time that has
  a fraction of a second. `bootc container ukify` computes the digest from the live files,
  fractions included. Image layers store whole seconds, so the image a machine pulls has a
  different digest than the one sealed into the UKI.
- **Workaround:** `Containerfile.uki` rounds those modification times down to the second right
  after the split (commit 3e257a8).
- **How to check an image:** `bootc container compute-composefs-digest` on the image mounted with
  `podman run --mount type=image` must equal `composefs.digest=` in the UKI's `.cmdline` section.
- **Ask:** should the digest (or the split step) use whole seconds, as layers do? The error message
  could also say which digests differ.

### systemd-sysusers never runs after an upgrade

- **Symptom:** a package that adds a system user (here Plasma Login Manager's `plasmalogin`) worked
  on fresh installs, but upgraded machines never got the user.
- **Cause:** `systemd-sysusers.service` has `ConditionNeedsUpdate=/etc`, which compares `/usr`
  with `/etc/.updated`. On a bootc system both come from the image, so the condition never fires
  after an upgrade, and `/etc/passwd` is the machine's own copy.
- **Workaround:** a drop-in that empties the condition, so sysusers runs at every boot. It only
  adds what's missing
  (`system_files/usr/lib/systemd/system/systemd-sysusers.service.d/every-boot.conf`).
- **Ask:** how do Fedora-based images handle this? If not at all, should bootc trigger it?

### `bootc container lint` wants chcon without SELinux

- **Symptom:** `Lint warning: runtime-deps: Missing required runtime dependencies: chcon`.
- **Cause:** Arch's coreutils doesn't build `chcon`, and this bootc is built without the selinux
  feature, so it never needs it.
- **Ask:** skip that dependency when bootc is built without SELinux.

### Already known upstream

- Type 1 ↔ UKI upgrades refused ("Conflicting boot types"): bootc-dev/bootc#2556. We have a patch
  that allows the move (it moved two machines); not offered yet.
- Installing from a `docker-archive` fails, an `oci-archive` works: composefs/composefs-rs#452.
- cosign v3's signatures can't be read by podman and bootc: containers/container-libs#388. We sign
  with cosign v2.

## systemd and dracut

### No ESP automount with an encrypted root

- **Symptom:** `/boot` stayed empty. `bootctl` couldn't find the ESP, so `systemd-boot-update.service`
  quietly stopped updating systemd-boot.
- **Cause (as far as we can tell):** with the root on a dm-crypt mapping, systemd-gpt-auto-generator
  looks for the ESP next to the mapping, which has no partition table. udev's
  `/dev/disk/by-designator/esp` link stayed "tentative", so a mount on it waited forever.
- **Workaround:** our own generator mounts the partition systemd-boot started from
  (`LoaderDevicePartUUID`) at `/boot` as an automount
  (`system_files/usr/lib/systemd/system-generators/esp-automount`).
- **Ask:** should gpt-auto fall back to `LoaderDevicePartUUID` when the root is encrypted?

### Passphrase prompt gives up after 90 seconds

- **Symptom:** waiting longer than 90 s at the disk passphrase prompt (UKI, root found and unlocked
  by gpt-auto) ended in emergency mode.
- **What didn't help:** `rd.systemd.default_device_timeout_sec=` on the command line.
- **Workaround:** `DefaultDeviceTimeoutSec=infinity` in the initramfs only, through a small dracut
  module (`system_files/usr/lib/dracut/modules.d/99wait-for-passphrase`).
- **Ask:** is the kernel argument meant to cover this device? Should an interactive passphrase
  prompt stop that timer?

### "Could not extend PCR" after a TPM unlock

- **Symptom:** after unlocking with the TPM, the boot log shows "Could not extend PCR" and "Could not
  extend NvPCR".
- **Cause:** systemd-cryptsetup wants to measure the volume into PCR 15 through `systemd-pcrextend`,
  which isn't in the initramfs. Adding dracut's module for it didn't help: it doesn't bring the
  socket `systemd-pcrextend` needs.
- **Status:** harmless for us (we bind to PCR 0 and 7). Worth a dracut issue.

## Kernel

### fs-verity on btrfs reported corruption

- **Symptom:** with the root on btrfs, fs-verity reported "FILE CORRUPTED" for Mesa's libgallium
  during boot. The same image on ext4 never did. We moved to ext4 and didn't reduce it to a
  reproducer.
- **Ask:** worth a btrfs report, if it can be reproduced outside bootc.

## Worth a line in the docs

### A TPM bound to PCR 7 unlocks for any image signed with the same key

PCR 7 records which certificate approved the boot, not what booted. With public images signed by
one key, anyone can make a USB stick from one of them (`bootc install` plus shim, no key needed). It
boots on the victim's machine with byte-identical PCR 0 and 7, its first-boot user setup gives a
root shell, and `systemd-cryptsetup attach … tpm2-device=auto` unlocks the victim's disk. Tested
in a VM (OVMF with Secure Boot, swtpm, our MOK enrolled).

- **What stops it:** a TPM PIN (`--tpm2-with-pin=yes`); with it the TPM refuses and locks out after
  a few wrong tries. A signed PCR 11 policy would be the PIN-less way.
- **The same applies to an installer stick** signed with the image key, which is worse if it logs
  in as root: replaying the `os-separator` measurement into PCR 0 and 7 with `systemd-pcrextend`
  unlocked enrolled disks. Ours is signed with a separate key.
- **Ask:** the sealed-image and UKI docs could warn that PCR 0+7 alone isn't enough when signed
  images are public.

### Enable links belong in /usr on non-Fedora bases

Arch, unlike Fedora, never applies presets when packages are installed. `systemctl enable` in a
Containerfile writes links to `/etc`, which on an installed system is the machine's own: when a later
image pointed `display-manager.service` at another login screen, installed machines kept the old
link and needed a fix by hand. (Links a later image dropped did go away with the `/etc` merge.)
We move every enable link to `/usr/lib/systemd/{system,user}` at the end of the build, keep masks in
`/etc`, and ship a preset that is only `disable *` (`finish/01systemctl.sh`). One side effect:
`systemctl is-enabled` then reports `disabled` for units that do start.

### The signature policy can live in /usr/share/containers

containers/image reads `/usr/share/containers/policy.json` when `/etc/containers/policy.json`
doesn't exist, and `registries.d` and `registries.conf.d` from `/usr/share/containers` too, with an
`/etc` file of the same name overriding. bootc honors all of it. That puts the signature rules
inside the sealed `/usr`, and updates to them reach every machine. The distro's default
`/etc/containers/policy.json` has to be removed, or it wins (`cosign-policy.sh`, `base/04settings.sh`).

### Secure Boot without a distro shim

Fedora's Microsoft-signed shim as `EFI/BOOT/BOOTX64.EFI`, with our signed systemd-boot as
`grubx64.efi` next to it, boots on any PC with Secure Boot on once the MOK is enrolled.
`bootctl update` recognizes that `grubx64.efi` and keeps it current, and leaves shim alone
(`system_files/usr/libexec/install-shim`).

### Writing your own installer around bootc install to-filesystem

- The image has to be in the host's own podman store at `/var/lib/containers`, because bootc reads
  it through `/proc/1/root`. To keep a live system's RAM free, we bind-mount a folder on the target
  disk there.
- `--skip-finalize`: bootc's final read-only remount fails while its own container runs from the
  target disk.
- `--karg` is refused for UKI images, so with LUKS the root has to be found and unlocked by
  gpt-auto (the partition type), not by `rd.luks.name`.

### Building a sealed UKI on small machines

`bootc container ukify` copies the whole image (about 11 GB here) into a temporary composefs
repository in `/var/tmp`. A tmpfs there runs GitHub's runners and small build hosts out of memory:
use a cache mount on disk (`Containerfile.uki`).
