#!/bin/bash
set -euxo pipefail

# Remove menu entries for KDE programs that stay installed but clutter the menu.
# KWrite (part of the kate package; Kate stays in the menu):
rm -f /usr/share/applications/org.kde.kwrite.desktop
# Emoji Selector, part of plasma-desktop:
rm -f /usr/share/applications/org.kde.plasma.emojier.desktop \
      /usr/share/kglobalaccel/org.kde.plasma.emojier.desktop
# Menu Editor (kmenuedit, needed by plasma-desktop; still opens via the launcher's
# right-click "Edit Applications"):
rm -f /usr/share/applications/org.kde.kmenuedit.desktop
# Qt's developer tools (qt6-tools, needed by kwin and plasma-workspace):
rm -f /usr/share/applications/assistant.desktop \
      /usr/share/applications/designer.desktop \
      /usr/share/applications/linguist.desktop \
      /usr/share/applications/qdbusviewer.desktop
