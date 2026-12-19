#!/bin/bash
set -euxo pipefail

# Apply settings.env: language, keyboard, timezone and the registries installs update from.
# build.sh has already loaded the settings into the environment.

# Locales: generate LOCALE and EXTRA_LOCALES, and make LOCALE the system language
for name in $LOCALE $EXTRA_LOCALES; do
    sed -i "s/^#\(${name//./\\.} \)/\1/" /etc/locale.gen
    # Stop on a misspelled locale instead of silently leaving it out
    grep -q "^${name//./\\.} " /etc/locale.gen
done
locale-gen
echo "LANG=$LOCALE" > /etc/locale.conf

# Text console: the keyboard layout (kbd name) and the font, from settings.env. The initramfs
# (finish/02initramfs.sh) takes both from here, so the disk unlock prompt uses them too.
# Stop on a misspelled font instead of silently falling back to the tiny kernel font
ls /usr/share/kbd/consolefonts/"$CONSOLE_FONT".* >/dev/null
printf 'KEYMAP=%s\nFONT=%s\n' "$CONSOLE_KEYMAP" "$CONSOLE_FONT" > /etc/vconsole.conf

# Keyboard for the login screen and the desktop, both read through localed
# (same file "localectl set-x11-keymap" writes)
install -Dm644 /dev/stdin /etc/X11/xorg.conf.d/00-keyboard.conf <<EOF
Section "InputClass"
        Identifier "system-keyboard"
        MatchIsKeyboard "on"
        Option "XkbLayout" "$KEYBOARD_LAYOUT"
        Option "XkbModel" "pc105"
EndSection
EOF

# Timezone. Without it, systemd-firstboot asks for one on the console at first boot
ln -sf "/usr/share/zoneinfo/$TIMEZONE" /etc/localtime

# Our registries and signed updates (cosign-policy.sh, shared with the installer). Every flavor's
# name comes from the FLAVORS build arg: the build only has its own folder.
: "${FLAVORS:?No flavor list: build with just build}"
# shellcheck disable=SC2086 # one argument per flavor
bash /ctx/cosign-policy.sh / /usr/share/containers/policy.json $FLAVORS
# The rules live in /usr, sealed with the rest of the image. containers-common also ships its
# default policy as /etc/containers/policy.json, which would override them: remove it. /etc then
# only has a policy.json if a machine adds its own (docs/security.md)
rm /etc/containers/policy.json
