#!/bin/bash
set -euxo pipefail

# Secure Boot: Fedora's shim and MokManager into /usr/lib/shim, from the shim stage in the
# Containerfile. install-shim puts them on the EFI partition, in front of our signed systemd-boot.
# The chain (shim, systemd-boot, UKI) is in docs/security.md.
#
# Nothing is signed here: build.sh never gets the key. The Containerfile's sign stage signs
# systemd-boot after it (secureboot/sign.sh says why). Without a signed systemd-boot install-shim
# does nothing, so an unsigned image just carries these two files.
#
# shimx64.efi starts grubx64.efi next to it (install-shim copies systemd-boot there),
# mmx64.efi is MokManager, the screen that enrolls the key
install -Dm644 -t /usr/lib/shim /ctx/shim/shimx64.efi /ctx/shim/mmx64.efi
