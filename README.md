# LWAB apps: the shared apt mirror

One apt repository for every company app, served by GitHub Pages at
**https://lw-sverige-ab.github.io/lwab-apps**. Each PC needs one source line and one key,
and Software Updater then updates every app. Only built packages live here, never code. The
source of this repository is kept in the File Manager project (`packaging/lwab-apps/`).

## How it works

- **`pool/main/<letter>/<package>/`** holds each app's `.deb` files. Only the newest 3
  versions of each package are kept.
- **`lwab-apps-archive`** is a small package every app depends on. It installs the key
  (`/usr/share/keyrings/lwab-apps-archive-keyring.gpg`) and the source line
  (`/etc/apt/sources.list.d/lwab-apps.list`). Apps never ship their own, so they can't clash.
  Raise `archive-package/VERSION` to change it.
- **`.github/workflows/rebuild.yml`** runs whenever something lands in `pool/`. It builds
  `lwab-apps-archive` if its version is new, rebuilds the index for all packages, signs it
  and publishes. One rebuild runs at a time.
- **`.github/workflows/add-package.yml`** is what an app's publish workflow calls to add its
  `.deb` files.

## Adding a new app

1. **Package depends on the mirror:** give the app's `.deb` `Depends: lwab-apps-archive`.
   It must not ship its own apt source or key.
2. **Mirror key secret:** give the app its own key to the mirror, so it can be taken away
   on its own later. Run once, in the app's folder (the private key goes straight into the
   app's secrets, then is deleted):

   ```sh
   ssh-keygen -q -t ed25519 -N "" -C "<app> → lwab-apps" -f /tmp/mirror-key
   gh repo deploy-key add /tmp/mirror-key.pub --allow-write --title "<app>" -R LW-Sverige-AB/lwab-apps
   gh secret set MIRROR_DEPLOY_KEY < /tmp/mirror-key
   shred -u /tmp/mirror-key /tmp/mirror-key.pub
   ```

   (An organization admin can instead make `MIRROR_DEPLOY_KEY` an organization secret, so
   every private repo has it.)
3. **Publish workflow:** build the `.deb` on Ubuntu 22.04, upload it as an artifact, then
   call this repository:

   ```yaml
   jobs:
     build:
       runs-on: ubuntu-22.04
       steps:
         - uses: actions/checkout@v4
         # ... build dist/<app>_<version>_amd64.deb ...
         - uses: actions/upload-artifact@v4
           with: { name: debs, path: dist/*.deb }
     mirror:
       needs: build
       uses: LW-Sverige-AB/lwab-apps/.github/workflows/add-package.yml@main
       with: { artifact: debs }
       secrets: { MIRROR_DEPLOY_KEY: ${{ secrets.MIRROR_DEPLOY_KEY }} }
   ```

4. **Done:** within a few minutes it's on the mirror, and every PC with any LWAB app gets
   it through Software Updater (`sudo apt install <app>` the first time).

## Secrets of this repository

- `APT_GPG_PRIVATE_KEY`: the signing key. It's the same key the File Manager update site
  used, so PCs that already trust that one trust this mirror too.
