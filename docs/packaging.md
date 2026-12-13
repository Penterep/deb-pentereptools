# Packaging and maintenance

This repository packages the system integration for Penterep Tools. The packages
create a shared Python virtual environment, install `ptmanager`, and provide
command launchers and desktop menu entries. Additional tools are installed by
`ptmanager` into the same environment.

## Installation details

For the installation command and basic usage, see the [README](../README.md).
All shell examples below run from the repository root.

The installer reads `ID` and `ID_LIKE` from `os-release`, downloads the matching
archive from `packages/` on GitHub, and invokes the native package manager:

| System family | Archive | Required package manager |
| --- | --- | --- |
| Debian / Ubuntu and derivatives | DEB | `apt-get` |
| Fedora / RHEL / Rocky / AlmaLinux and derivatives | RPM | `dnf` |
| openSUSE / SUSE and derivatives | RPM | `zypper` |

Unknown systems or a missing package manager cause an error before downloading.
Both formats use the distribution default `/usr/bin/python3`. That interpreter
must support `venv`, `ensurepip` and the Python packages being installed. The
RPM requires a default Python of at least 3.10; see
[RPM packaging](rpm.md) for dependencies and tested systems. Package configuration also needs network access
to install or upgrade `ptmanager` and retrieve the tool list. The RPM is currently
unsigned; the zypper invocation permits that local RPM while retaining repository
signature checks.

When publishing, commit `scripts/install.sh` and both referenced archives in
`packages/` together. The public command uses GitHub `main`, so local changes
only take effect after they are committed and pushed there.

After installation:

```bash
ptmanager --tools-list
ptmanager --tools-install
```

The second command installs all available tools. Tool installation, updates and
removal require root privileges for this system-wide environment; `ptmanager`
requests them through `sudo` when needed. Ordinary generated tool launchers do
not elevate privileges or require manual virtual environment activation.

The `penterep-tools` command opens a privileged shell with the environment
activated. It is an administration helper, not a prerequisite for running tools.

Published installers use the same filename pattern for both formats:
`packages/penterep-tools-<version>.deb` and `packages/penterep-tools-<version>.rpm`.
Both currently have version `0.3`. Architecture and the RPM packaging release
remain in package metadata; they are omitted from the download filenames.

## Source layout

All build inputs and local build output live under `build/`:

```text
build/
├── build-deb.sh
├── build-rpm.sh
├── package-root/
├── rpm/
└── output/          # ignored by git
```

`scripts/install.sh` remains the public installer; `packages/` contains the
artifacts published for installation.

`build/package-root` mirrors the installed filesystem. Its `DEBIAN` directory contains
package metadata and scripts run by `dpkg`; it is not installed as `/DEBIAN`.

| Source | Responsibility |
| --- | --- |
| [docs/](../docs/) | Packaging, build and maintenance documentation. |
| [packages/](../packages/) | Ready-to-install DEB and RPM artifacts tracked in git. |
| [packages/source/](../packages/source/) | Source RPMs for rebuilding the corresponding binary packages. |
| `build/output/` | Local DEB/RPM build output and validation logs; ignored by git. |
| [build/build-deb.sh](../build/build-deb.sh) | Build a DEB from the shared source tree with root ownership. |
| [build/build-rpm.sh](../build/build-rpm.sh) | Build a noarch RPM and source RPM from the shared source tree. |
| [build/rpm/penterep-tools.spec.in](../build/rpm/penterep-tools.spec.in) | RPM metadata, dependencies, file ownership and lifecycle scriptlets. |
| [build/rpm/postun-prefix.sh](../build/rpm/postun-prefix.sh) | Translate final RPM removal into the shared cleanup action; skip cleanup during upgrades. |
| [tests/rpm-smoke.sh](../tests/rpm-smoke.sh) | Exercise RPM installation, upgrade, reinstall and removal in disposable containers. |
| [scripts/install.sh](../scripts/install.sh) | Detect the distribution and install the published DEB or RPM with its native package manager. |
| [tests/test_install.py](../tests/test_install.py) | Check installer routing and failure handling with isolated command stubs. |
| [DEBIAN/control](../build/package-root/DEBIAN/control) | Package name, version and Debian dependencies. |
| [DEBIAN/preinst](../build/package-root/DEBIAN/preinst) | Protect the old environment before an upgrade from 0.2. |
| [DEBIAN/postinst](../build/package-root/DEBIAN/postinst) | Restore legacy state, create/reuse the environment, install `ptmanager`, register tools. |
| [DEBIAN/prerm](../build/package-root/DEBIAN/prerm) | Display removal progress; leave cleanup to `postrm`. |
| [DEBIAN/postrm](../build/package-root/DEBIAN/postrm) | Handle upgrade recovery and remove generated files and application state on uninstall. |
| [usr/lib/penterep-tools/ptvenv](../build/package-root/usr/lib/penterep-tools/ptvenv) | Create a missing virtual environment with pip. |
| [usr/lib/penterep-tools/register-tools](../build/package-root/usr/lib/penterep-tools/register-tools) | Add/remove command launchers, desktop entries and registration records. |
| [usr/lib/penterep-tools/exec-tool](../build/package-root/usr/lib/penterep-tools/exec-tool) | Run a tool from the desktop menu, then keep an interactive shell open. |
| [usr/bin/penterep-tools](../build/package-root/usr/bin/penterep-tools) | Open the administration shell. |
| `etc/xdg/menus/`, `usr/share/desktop-directories/`, `usr/share/icons/` | Static desktop menu definition, directory entry and icon. |

`ptmanager` itself is distributed separately through pip. This repository owns
package lifecycles and system integration, not the implementation of each tool.

## Installed and generated files

| Path | Contents and owner of the lifecycle |
| --- | --- |
| `/usr/lib/penterep-tools/` | Helpers shipped in the package and managed by dpkg/RPM. |
| `/usr/bin/penterep-tools` | Administration helper shipped in the package. |
| `/opt/penterep-tools/penterep-tools/` | Shared environment containing `ptmanager`, tools and their dependencies; managed through pip. |
| `/opt/penterep-tools/scripts/<tool>` | Registration records used to identify files for cleanup. |
| `/usr/bin/<tool>` | Generated launchers that execute the corresponding environment entry point. |
| `/usr/share/applications/penterep-<tool>.desktop` | Generated desktop entries. |
| `/opt/.penterep-tools-upgrade` | Temporary protection of the old application directory during the 0.2 migration. |

Generated launchers and desktop entries are not individual files in the DEB/RPM
archive. The helper creates them and `postrm` cleans them up using registration
records and ownership markers. Existing unrelated files are not overwritten.

All tools share one set of Python dependencies. Their dependency requirements
must therefore be compatible.

## DEB installation and upgrade flow

1. `apt-get` resolves the DEB dependencies and invokes dpkg.
2. `preinst` protects the application directory when upgrading from 0.2.
3. dpkg unpacks the package files and runs the relevant maintainer scripts.
4. `postinst` restores any protected directory, then calls `ptvenv`. The helper
   creates the environment only if its directory is missing; it does not
   validate or repair an existing environment.
5. `postinst` installs/upgrades `ptmanager` through the environment's Python.
   The DEB does not pin the ptmanager version or upgrade every installed tool.
6. `register-tools` reads `ptmanager --tools-list`, selects installed tools and
   generates their launchers and menu entries, plus entries for `ptmanager` and
   `ptlibs`. The list is currently parsed from the text table.

The registration helper has three entry points:

| Invocation | Effect |
| --- | --- |
| `register-tools` | Register tools selected from the manager's list. |
| `register-tools TOOL` | Register a named tool after its installation. |
| `register-tools --remove TOOL` | Remove the named tool's managed launcher, menu entry and record. |

These refer to `/usr/lib/penterep-tools/register-tools`, not a command installed
on `PATH`. Both `postinst` and `ptmanager` call that absolute path. Registration
alone does not install or uninstall Python packages.

### Compatibility with version 0.2

The old 0.2 `postrm` deletes `/opt/penterep-tools` even during an upgrade.
`preinst` temporarily moves that directory aside, and `postinst` restores it
before proceeding. Recovery branches handle selected aborted upgrade actions.
The migration also removes legacy launchers from `/usr/local/bin` and handles
the old malformed `ptlibs,` registration record.

Keep the code marked `LEGACY_0_2_MIGRATION` while direct upgrades from 0.2 must
preserve installed tools. It spans `preinst`, `postinst`, `postrm` and
`register-tools`; review those parts together when retiring compatibility.

```bash
grep -RIn 'LEGACY_0_2_MIGRATION' build/package-root
```

## Removal and user configuration

The current `postrm` preserves application state when called with `upgrade`.
For `remove`, `purge` or `disappear`, it removes recorded, positively identified
launchers/menu entries and deletes `/opt/penterep-tools` and the migration backup.
**Even a normal package removal deletes the shared environment and all data
inside that application directory.**

The DEB maintainer scripts do not delete configuration from home directories.
Removing an individual tool through `ptmanager` is a separate operation: its
uninstall hook can delete `.penterep/<tool>` in the executing account's home.

## DEB build and release

Install `dpkg` (providing `dpkg-deb`) on the build machine. Building does not
require sudo or network access. The script reads the version from
`build/package-root/DEBIAN/control` and writes `penterep-tools-<version>.deb`
into `build/output/`, which is ignored by git. An optional argument selects
another output directory:

```bash
./build/build-deb.sh
./build/build-deb.sh /tmp/penterep-deb-output
```

Run these release steps from the repository root:

1. Update `Version` in `build/package-root/DEBIAN/control` for a new release.
2. Record the release changes under that version in `CHANGELOG.md`.
3. Build with root ownership, preserving executable permissions on the scripts:

```bash
version=$(sed -n 's/^Version: //p' build/package-root/DEBIAN/control)
./build/build-deb.sh
dpkg-deb --info "build/output/penterep-tools-${version}.deb"
dpkg-deb --contents "build/output/penterep-tools-${version}.deb"
```

4. Verify the resulting archive in a disposable Debian/Ubuntu VM using the
   scenarios below.
5. Copy the verified archive into `packages/`:

```bash
mkdir -p packages
cp "build/output/penterep-tools-${version}.deb" packages/
```

6. Update `DEB_URL` in `scripts/install.sh` to the new path under `packages/`.
   Commit the archive and installer update together, then push them to `main`
   so the raw GitHub URL resolves to the corresponding archive.

Editing `build/package-root` does not update the existing `.deb` files. The bootstrap
installer uses the published archive, not the source tree. No version bump or
archive rebuild is implied by editing the changelog. The DEB 0.3 in
`packages/` is the existing archive, moved without rebuilding; it does not
include the changes listed under [Source cleanup](../CHANGELOG.md#source-cleanup). The old 0.2 archive has
been removed from the working tree; upgrade compatibility remains in the code.

### Verification scenarios

Use a disposable system: removal intentionally deletes the application
runtime. These are checks to perform before release, not a claim that they
have already passed for the current working tree.

| Scenario | Check |
| --- | --- |
| Fresh install | apt completes; `ptmanager --tools-list` works; its launcher and menu entry exist. |
| Tool install/remove | A tool installed through `ptmanager` gets a working launcher/menu entry; removing it cleans those entries. |
| Upgrade from 0.2 | Previously installed tools remain available; the migration backup is restored; legacy launchers are cleaned up. |
| Upgrade from 0.3 | Existing tools remain installed and registration succeeds. |
| Reinstall | Configuration succeeds again without duplicate menu entries. |
| Remove and purge | Application state and managed entries are removed; unrelated files and home configuration remain. |

Install the archive built above:

```bash
sudo apt-get install "./build/output/penterep-tools-${version}.deb"
```

Use `--reinstall` for the reinstall check. For dependency verification inside
the environment, run:

```bash
/opt/penterep-tools/penterep-tools/bin/python -m pip check
```

For a failed configuration, first inspect the apt/dpkg output and verify the
helper paths, environment activation file and Python interpreter. An existing
but incomplete environment is not repaired automatically by `ptvenv`.

Check the bootstrap installer without installing packages or accessing the network:

```bash
python3 -B -m unittest discover -s tests -p test_install.py
```

## License

This packaging repository is licensed under the GNU General Public License,
version 3 only (`GPL-3.0-only`); see [LICENSE](../LICENSE). Separately downloaded
Python tools and dependencies retain their own licenses.
