#!/bin/bash
set -ouex pipefail

# Tell dracut where systemd units are, so bootc's dracut module finds them (same as bootcrew)
printf "systemdsystemconfdir=/etc/systemd/system\nsystemdsystemunitdir=/usr/lib/systemd/system\n" \
    > /usr/lib/dracut/dracut.conf.d/30-bootc-arch-bootc-module.conf

# Generic initramfs with the ostree and bootc modules, our wait-for-passphrase
# (system_files/usr/lib/dracut/modules.d: no time limit at the disk passphrase prompt), and
# tpm2-tss for TPM unlock (named here so the build fails if base/01base.sh loses tpm2-tools), and
# systemd-pcrextend: after unlocking, systemd-cryptsetup measures the volume into the TPM with its
# helper; without it the initramfs logs "Could not extend PCR" (harmless for a PCR 7 binding, but
# the measurements systemd expects for other TPM policies would be missing)
printf 'reproducible=yes\nhostonly=no\ncompress=zstd\nadd_dracutmodules+=" ostree bootc wait-for-passphrase tpm2-tss systemd-pcrextend "\n' \
    > /usr/lib/dracut/dracut.conf.d/30-bootc-arch-bootc-container-build.conf

# VM testing: include the vsock driver, so /dev/vsock exists before systemd-ssh-generator
# runs and "just ssh" works. udev only loads it when there's a vsock device (VMs only).
printf 'add_drivers+=" vmw_vsock_virtio_transport "\n' \
    > /usr/lib/dracut/dracut.conf.d/30-bootc-arch-vsock.conf

# Build it next to the kernel, where bootc looks for it.
# There's only one kernel in the image (the "linux" package).
KVER=$(ls /usr/lib/modules)
dracut --force --kver "$KVER" "/usr/lib/modules/$KVER/initramfs.img"
