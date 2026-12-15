#!/bin/bash
# Build lwab-apps-archive: the small package every LWAB app depends on. It holds the
# mirror's public key and the one apt source line, so all apps share a single source
# (no app ships its own, so they never clash), and the key can be renewed in one place.
#
#   scripts/build-archive-package.sh    (from the mirror's top folder; GPG_KEY_ID set)
#
# Writes pool/main/l/lwab-apps-archive/lwab-apps-archive_<VERSION>_all.deb unless that
# version is already there. Raise archive-package/VERSION to ship a change.
set -euo pipefail
: "${GPG_KEY_ID:?Set GPG_KEY_ID}"
URL=${MIRROR_URL:-https://lw-sverige-ab.github.io/lwab-apps}
VERSION=$(tr -d ' \n' < archive-package/VERSION)
OUT=pool/main/l/lwab-apps-archive
DEB=$OUT/lwab-apps-archive_${VERSION}_all.deb
if [ -f "$DEB" ]; then
  echo "lwab-apps-archive $VERSION is already published."
  exit 0
fi
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
mkdir -p "$STAGE/DEBIAN" "$STAGE/usr/share/keyrings" "$STAGE/etc/apt/sources.list.d"
gpg --batch --yes --export "$GPG_KEY_ID" > "$STAGE/usr/share/keyrings/lwab-apps-archive-keyring.gpg"
echo "deb [arch=amd64 signed-by=/usr/share/keyrings/lwab-apps-archive-keyring.gpg] $URL stable main" \
  > "$STAGE/etc/apt/sources.list.d/lwab-apps.list"
cat > "$STAGE/DEBIAN/control" <<EOF
Package: lwab-apps-archive
Version: $VERSION
Architecture: all
Maintainer: LWAB apps <apps@localhost>
Section: misc
Priority: optional
Homepage: $URL
Description: Update source and signing key for LWAB apps
 Lets Software Updater install and update the company's own apps from the
 shared LWAB apps mirror.
EOF
echo /etc/apt/sources.list.d/lwab-apps.list > "$STAGE/DEBIAN/conffiles"
mkdir -p "$OUT"
dpkg-deb --root-owner-group --build "$STAGE" "$DEB"
echo "Built $DEB"
