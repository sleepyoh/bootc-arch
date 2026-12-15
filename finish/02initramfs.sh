#!/bin/bash
set -ouex pipefail

# Build the initramfs next to the kernel, where bootc looks for it. Its settings are in
# system_files/usr/lib/dracut/dracut.conf.d/30-bootc-arch.conf.
# There's only one kernel in the image (the "linux" package).
KVER=$(ls /usr/lib/modules)
dracut --force --kver "$KVER" "/usr/lib/modules/$KVER/initramfs.img"
