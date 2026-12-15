#!/bin/bash
set -ouex pipefail

# Secure Boot: shim, and systemd-boot signed with our key. After every package, so nothing
# replaces systemd-boot unsigned afterwards.
#
# The chain (shim, systemd-boot, UKI) is in docs/security.md. shim is Fedora's, from the shim stage
# in the Containerfile; install-shim puts it on the EFI partition.
#
# The kernel is deliberately NOT signed on its own: it would boot with any initramfs and command
# line, getting around the sealed UKI, and a signature can't be taken back (short of a new key on
# every PC). So an image from "just build", before just uki, only boots with Secure Boot off.
#
# The key is the build secret mok_key (secureboot/MOK.key).

key=/run/secrets/mok_key
cert=/ctx/secureboot/MOK.crt
if [[ ! -s "$key" ]]; then
    echo "No Secure Boot key (secureboot/MOK.key): the image is unsigned, Secure Boot must be off"
    exit 0
fi
# Signed with a key whose certificate isn't secureboot/MOK.crt, nothing would boot
if [[ "$(openssl pkey -in "$key" -pubout)" != "$(openssl x509 -in "$cert" -noout -pubkey)" ]]; then
    echo "secureboot/MOK.key doesn't belong to secureboot/MOK.crt" >&2
    exit 1
fi

# shimx64.efi starts grubx64.efi next to it (install-shim copies systemd-boot there),
# mmx64.efi is MokManager, the screen that enrolls the key
install -Dm644 -t /usr/lib/shim /ctx/shim/shimx64.efi /ctx/shim/mmx64.efi

# sbsigntools only for the signing, removed again below
pacman -S --noconfirm sbsigntools

# systemd-boot: "bootctl install" and "bootctl update" use the .signed file when there is one
boot=/usr/lib/systemd/boot/efi/systemd-bootx64.efi
sbsign --key "$key" --cert "$cert" --output "$boot.signed" "$boot"
sbverify --cert "$cert" "$boot.signed"

# The certificate, for enrolling it: mokutil --import /usr/lib/shim/MOK.der
openssl x509 -in "$cert" -outform DER -out /usr/lib/shim/MOK.der

pacman -Rns --noconfirm sbsigntools
