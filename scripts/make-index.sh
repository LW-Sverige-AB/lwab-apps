#!/bin/bash
# Rebuild the apt index of the shared LWAB apps mirror from every package in pool/.
#
#   scripts/make-index.sh            (run from the mirror's top folder)
#
# Every app publishes its .deb files to pool/main/<first letter>/<package>/; this writes
# dists/stable/... (Packages, Release, InRelease, Release.gpg), the public key and the
# front page, for all apps at once. Only the newest KEEP versions of each package stay.
#
# Environment:
#   GPG_KEY_ID   the key that signs the index (required: the PCs only trust signed indexes)
#   MIRROR_URL   the public address (for the front page)
#   KEEP         versions kept per package (default 3)
set -euo pipefail

DIST=stable
COMP=main
ARCH=amd64
KEEP=${KEEP:-3}
: "${GPG_KEY_ID:?Set GPG_KEY_ID: the mirror is only published signed.}"
URL=${MIRROR_URL:-https://lw-sverige-ab.github.io/lwab-apps}

# the newest KEEP versions of each package stay; older ones leave the pool
for dir in pool/$COMP/*/*/; do
  [ -d "$dir" ] || continue
  mapfile -t old < <(
    for deb in "$dir"*.deb; do
      [ -f "$deb" ] && printf '%s\t%s\n' "$(dpkg-deb -f "$deb" Version)" "$deb"
    done | sort -t$'\t' -k1,1 -V -r | tail -n +$((KEEP + 1)) | cut -f2
  )
  for f in "${old[@]}"; do
    [ -n "$f" ] && git rm -q -f "$f" 2>/dev/null || rm -f "$f"
  done
done

mkdir -p "dists/$DIST/$COMP/binary-$ARCH"
PKGS="dists/$DIST/$COMP/binary-$ARCH/Packages"
: > "$PKGS"
ROWS=""
while IFS= read -r deb; do
  dpkg-deb -f "$deb" >> "$PKGS"
  {
    echo "Filename: $deb"
    echo "Size: $(stat -c %s "$deb")"
    echo "MD5sum: $(md5sum "$deb" | cut -d' ' -f1)"
    echo "SHA256: $(sha256sum "$deb" | cut -d' ' -f1)"
    echo
  } >> "$PKGS"
  ROWS="$ROWS<tr><td>$(dpkg-deb -f "$deb" Package)</td><td>$(dpkg-deb -f "$deb" Version)</td></tr>"
done < <(find pool -name '*.deb' | sort)
gzip -9kf "$PKGS"

(
  cd "dists/$DIST"
  {
    echo "Origin: LWAB apps"
    echo "Label: LWAB apps"
    echo "Suite: $DIST"
    echo "Codename: $DIST"
    echo "Architectures: $ARCH"
    echo "Components: $COMP"
    echo "Date: $(LC_ALL=C date -Ru)"
    for sum in MD5Sum:md5sum SHA256:sha256sum; do
      echo "${sum%%:*}:"
      for f in $COMP/binary-$ARCH/Packages $COMP/binary-$ARCH/Packages.gz; do
        echo " $(${sum#*:} "$f" | cut -d' ' -f1) $(stat -c %s "$f") $f"
      done
    done
  } > Release
  gpg --batch --yes --default-key "$GPG_KEY_ID" --clearsign -o InRelease Release
  gpg --batch --yes --default-key "$GPG_KEY_ID" -abs -o Release.gpg Release
)
gpg --batch --yes --export "$GPG_KEY_ID" > lwab-apps-archive-keyring.gpg

cat > index.html <<EOF
<!doctype html><meta charset="utf-8"><title>LWAB apps</title>
<style>body{font-family:sans-serif;max-width:720px;margin:40px auto;padding:0 16px;color:#1f2937}
pre{background:#f3f5f8;padding:12px;border-radius:6px;overflow:auto}td{padding:2px 16px 2px 0}</style>
<h1>LWAB apps</h1>
<p>Set up a computer once (open a terminal and paste), then install apps with apt or Software:</p>
<pre>wget -qO- $URL/lwab-apps-archive-keyring.gpg | sudo tee /usr/share/keyrings/lwab-apps-archive-keyring.gpg &gt;/dev/null
echo "deb [arch=amd64 signed-by=/usr/share/keyrings/lwab-apps-archive-keyring.gpg] $URL $DIST $COMP" | sudo tee /etc/apt/sources.list.d/lwab-apps.list
sudo apt update &amp;&amp; sudo apt install lwab-apps-archive</pre>
<p>New versions arrive through Software Updater.</p>
<table><tr><th align=left>Package</th><th align=left>Version</th></tr>$ROWS</table>
EOF
echo "Index written for $(grep -c '^Package:' "$PKGS") package files."
