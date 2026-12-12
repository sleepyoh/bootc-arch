#!/bin/bash
# Lets the initramfs wait for the disk passphrase as long as it takes. A UKI finds and unlocks the
# encrypted root through gpt-auto (no root= or rd.luks.name), and then systemd's default 90 seconds
# for the root device apply: after that the boot ends in emergency mode, even if the passphrase is
# typed afterwards. Only in the initramfs; the installed system keeps its normal device timeout.
# Not rd.systemd.default_device_timeout_sec= on the command line: tried, it didn't help, and a UKI's
# command line is the same for every machine anyway.
# Added by finish/02initramfs.sh.

# Only when asked for (add_dracutmodules), never picked up on its own
check() { return 255; }

depends() { echo systemd; }

install() {
    inst_simple "$moddir/wait-for-passphrase.conf" /etc/systemd/system.conf.d/50-wait-for-passphrase.conf
}
