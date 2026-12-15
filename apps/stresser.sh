#!/bin/bash
set -euxo pipefail

# Stresser (my own CPU/GPU stress test and monitor), built from the PKGBUILD in its GitHub repo,
# which packages the latest commit against the image's current Qt (qt6-base, its dependency).
bash /ctx/apps/makepkg.sh https://github.com/sleepyoh/stresser.git packaging/arch

# Let wheel read RAPL energy counters (package and core) so Stresser can show package power
# without root. Root-only by default because of PLATYPUS (CVE-2020-8694), so the stresser
# package only ships this rule commented out; this image opts in, accepted on a single-user PC.
install -Dm644 /dev/stdin /usr/lib/udev/rules.d/70-rapl.rules <<'RULE'
ACTION=="add", SUBSYSTEM=="powercap", KERNEL=="intel-rapl:*", RUN+="/usr/bin/chgrp wheel /sys%p/energy_uj", RUN+="/usr/bin/chmod g+r /sys%p/energy_uj"
RULE
