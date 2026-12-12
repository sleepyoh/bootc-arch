#!/bin/bash
set -ouex pipefail

# Secure Boot: shim, and the kernel and systemd-boot signed with our key. After every package,
# so nothing replaces them unsigned afterwards.
#
# A PC with Secure Boot on only starts what Microsoft signed. shim is: Fedora's copy, from the shim
# stage in the Containerfile. It starts systemd-boot and the kernel, signed here with our own key,
# once that key is in shim's own list (MOK, enrolled once per PC). install-shim puts shim on the
# EFI partition (system_files/usr/libexec/install-shim).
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

# The kernel: bootc copies it from here to the EFI partition for every deployment. The initramfs
# next to it isn't checked by Secure Boot (only a UKI would cover it).
KVER=$(ls /usr/lib/modules)
vmlinuz=/usr/lib/modules/$KVER/vmlinuz
sbsign --key "$key" --cert "$cert" --output /tmp/vmlinuz.signed "$vmlinuz"
cat /tmp/vmlinuz.signed > "$vmlinuz"
sbverify --cert "$cert" "$vmlinuz"

# systemd-boot: "bootctl install" and "bootctl update" use the .signed file when there is one
boot=/usr/lib/systemd/boot/efi/systemd-bootx64.efi
sbsign --key "$key" --cert "$cert" --output "$boot.signed" "$boot"
sbverify --cert "$cert" "$boot.signed"

# The certificate, for enrolling it: mokutil --import /usr/lib/shim/MOK.der
openssl x509 -in "$cert" -outform DER -out /usr/lib/shim/MOK.der

pacman -Rns --noconfirm sbsigntools
