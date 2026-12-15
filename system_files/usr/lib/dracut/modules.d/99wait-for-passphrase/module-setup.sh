#!/bin/bash
# Lets the initramfs wait for the disk passphrase as long as it takes. Otherwise systemd gives up
# on the root device after 90 seconds (a UKI finds it through gpt-auto) and the boot ends in
# emergency mode. Only in the initramfs. Not rd.systemd.default_device_timeout_sec=: tried, it
# didn't help. Added in dracut.conf.d/30-bootc-arch.conf.

# Only when asked for (add_dracutmodules), never picked up on its own
check() { return 255; }

depends() { echo systemd; }

install() {
    inst_simple "$moddir/wait-for-passphrase.conf" /etc/systemd/system.conf.d/50-wait-for-passphrase.conf
}
