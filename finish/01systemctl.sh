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
# Removes /etc copies of the links moved to /usr below, on machines installed before the move
systemctl enable dedupe-enable-links.service

# Move the enable links from /etc to /usr. systemctl enable writes them to /etc, which on an
# installed system is the machine's own: a link there stays when an update changes it (a service
# the image stops enabling, another login screen). In /usr they come with every update, and /etc
# only holds what a machine changes itself. So on a machine, "systemctl disable" can't switch off
# what the image enables: "systemctl mask" can. The masks above stay in /etc (a mask in /usr would
# replace the unit file itself). The user units' links come from the packages' install scripts
# (pipewire's sockets, ...). Keep this after every enable, here and in the flavor.
for scope in system user; do
    etc=/etc/systemd/$scope
    usr=/usr/lib/systemd/$scope
    while read -r link; do
        name=${link#"$etc"/}
        if [[ -L "$usr/$name" ]]; then
            # The package ships the same link (ctrl-alt-del.target): fine if it names the same unit
            [[ "$(basename "$(readlink "$usr/$name")")" == "$(basename "$(readlink "$link")")" ]] ||
                { echo "$usr/$name and $link name different units" >&2; exit 1; }
            rm "$link"
        elif [[ -e "$usr/$name" ]]; then
            echo "$usr/$name exists and isn't a link, can't move $link there" >&2
            exit 1
        else
            install -d "$(dirname "$usr/$name")"
            mv "$link" "$usr/$name"
        fi
    done < <(find "$etc" -type l ! -lname /dev/null)
    find "$etc" -mindepth 1 -type d -empty -delete
done

# On first boot, systemd applies preset files to every unit ("preset-all"). Arch never applies
# presets at package install, so without this, 90-systemd.preset would switch on networkd,
# homed and more on first boot. This one comes first and enables nothing: what this image enables
# is linked in /usr above, which presets don't touch. First boot then writes no links into /etc.
echo 'disable *' > /usr/lib/systemd/system-preset/00-bootc-arch.preset
