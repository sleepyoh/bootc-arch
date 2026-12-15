#!/bin/bash
set -euxo pipefail

# drydock (my own update app for this image), built from the PKGBUILD in its GitHub repo, which
# packages the latest commit.
# --nocheck: the tests need a Qt display, which the build container doesn't have
bash /ctx/apps/makepkg.sh https://github.com/sleepyoh/drydock.git packaging/arch --nocheck
