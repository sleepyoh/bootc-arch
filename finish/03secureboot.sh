#!/bin/bash
set -ouex pipefail

# Secure Boot: shim, and systemd-boot signed with our key. After every package, so nothing
# replaces systemd-boot unsigned afterwards.
#
# A PC with Secure Boot on only starts what Microsoft signed. shim is: Fedora's copy, from the shim
# stage in the Containerfile. It starts systemd-boot, signed here with our own key, once that key is
# in shim's own list (MOK, enrolled once per PC). install-shim puts shim on the EFI partition
# (system_files/usr/libexec/install-shim). systemd-boot then starts the signed UKI, which just uki
# makes after rechunking (Containerfile.uki).
#
# The kernel is deliberately NOT signed on its own. The UKI's signature covers the kernel, the
# initramfs and the command line with the composefs digest, together. A kernel signed by itself
# would boot with any initramfs and any command line: anyone with access to the EFI partition could
# start it with their own initramfs and get around all of that. And a signature can't be taken back
# (short of a new key on every PC). So an image straight from "just build", before rechunk and
# just uki, has an unsigned kernel and only boots with Secure Boot off.
#
# The key is the build secret mok_key (secureboot/MOK.key, see the Containerfile). Without it,
# e.g. in a fork that hasn't made its own key, the image gets neither shim nor signatures and needs
# Secure Boot off.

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
