#!/usr/bin/bash
set -euxo pipefail

# Enable services. Arch enables almost nothing by default, so everything needed is listed here.
# The login screen is enabled by the flavor.
systemctl enable NetworkManager.service
systemctl enable systemd-timesyncd.service
systemctl enable podman.socket
systemctl enable fstrim.timer
systemctl enable avahi-daemon.service # finds SMB shares and other devices on the network (Dolphin, Remmina)
systemctl enable smartd.service       # watches the disks' SMART health and logs warnings

# Kept from systemd's own defaults (90-systemd.preset):
systemctl enable systemd-resolved.service    # DNS for NetworkManager, same as Fedora
systemctl enable systemd-boot-update.service # keeps systemd-boot on the ESP up to date (bootc doesn't)
systemctl enable remote-fs.target            # network mounts at boot
systemctl enable reboot.target               # Ctrl+Alt+Del on the console
systemctl enable getty@.service              # text logins: tty1, and autovt@ for Ctrl+Alt+F2-F6
systemctl enable systemd-coredumpd.service   # records program crashes (coredumpctl)
systemctl enable systemd-pstore.service      # saves the kernel log after a kernel crash

# systemd-homed is part of the systemd package and never used here: mask it so nothing can
# start it. (pam_systemd_home in /etc/pam.d/system-auth skips itself when homed isn't running.)
systemctl mask systemd-homed.service \
               systemd-homed-activate.service \
               systemd-homed-firstboot.service

# First boot: ask for a username and password on the console before the login screen starts
# (system_files/usr/libexec/first-user)
systemctl enable first-user.service

# On first boot, systemd applies preset files to every unit ("preset-all"). Arch never applies
# presets at package install, so without this, 90-systemd.preset would switch on networkd,
# homed and more on first boot. Write a preset that matches exactly what's enabled so far
# (here and by the flavor), and disables everything else. Keep this last.
systemctl list-unit-files --state=enabled --no-legend | awk '{print "enable " $1}' \
    > /usr/lib/systemd/system-preset/00-bootc-arch.preset
echo 'disable *' >> /usr/lib/systemd/system-preset/00-bootc-arch.preset
cat /usr/lib/systemd/system-preset/00-bootc-arch.preset
