# Changelog

## 0.3

### Packaging and documentation

- Use the default system `/usr/bin/python3` for RPM environments instead of
  requiring Python 3.11. Incremented the RPM packaging release to 2 so existing
  installs can upgrade; existing virtual environments are preserved. Reject an
  incompatible default Python below 3.10 without installing a parallel version.

- Added `build/build-deb.sh` with version detection, root-owned archive
  contents, configurable output directory and cleanup on build failure.

- Consolidated package sources, RPM metadata, the build script and ignored
  local build output under `build/`; updated documentation paths.

- Simplified the main README to installation and usage; moved packaging and
  maintenance documentation into `docs/`, also included in future RPM builds.

- Unified published installer filenames as `penterep-tools-<version>.deb` and
  `penterep-tools-<version>.rpm`, with matching download URLs and instructions.
  Package versions and contents are unchanged.

- Declared GPL-3.0-only for the packaging repository and included the license
  text in the binary and source RPMs.

- Made the common bootstrap installer select DEB/apt, RPM/dnf or RPM/zypper
  from the system identity, with early prerequisite checks and temporary-file
  cleanup on errors. Added isolated installer routing and failure checks.

- Added a shared-source noarch RPM build and source RPM using the system Python,
  upgrade-safe cleanup, container lifecycle tests and RPM documentation.
- Moved the existing DEB 0.3 and binary RPM into `packages/`, with source RPMs
  in `packages/source/` for git publication. Updated the bootstrap download path
  and removed the old DEB 0.2 archive. DEB 0.3 was not rebuilt; legacy upgrade
  support remains unchanged.

- Documented package layout, installation/removal behavior, legacy migration,
  release steps and verification scenarios; clarified script comments.

### Source cleanup

These changes are included in the RPM. The existing DEB 0.3 archive has not
been rebuilt and does not include them.

- Removed the unused duplicate `/usr/bin/register-tools`; both `ptmanager`
  and `postinst` use the helper in `/usr/lib/penterep-tools` directly.
- Removed unused Python version detection from `postinst`.
- Run pip through the virtual environment's Python interpreter during installation.

### Fixed in the original DEB release

- Fixed `sudo ptmanager` on systems where `/usr/local/bin` is not included in
  the `sudo` secure path.
- Preserved the existing virtual environment and installed tools during
  upgrades from version 0.2.
- Prevented package upgrades from triggering destructive uninstall cleanup.
- Fixed installed tool version detection when `ptmanager` runs from the
  Penterep virtual environment without activating its shell PATH.
- Removed launchers and application menu entries when tools are uninstalled.

### Changed in the original DEB release

- Launchers are now generated in `/usr/bin`.
- Legacy launchers in `/usr/local/bin` are removed and regenerated.
- Package helper files were moved to standard system locations.
- The `register-tools` helper was moved from `/usr/bin` to
  `/usr/lib/penterep-tools`.
- Added a bootstrap installation script and simplified installation
  instructions.
- Added a `Penterep Tools` desktop menu with entries for installed tools.

## 0.2

- Initial packaged version.
