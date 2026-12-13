# RPM packaging

The RPM packages the same `build/package-root/usr` and `build/package-root/etc` files as the
DEB. It creates the same shared environment, installs `ptmanager`, and uses the
same registration helper. This is a vendor bootstrap package: Python applications
are fetched during installation, not bundled as distribution Python packages.

## Build

Install `rpm-build`, GNU tar and the usual shell/coreutils tools on the build
machine. The build itself uses local sources and does not download Python tools.
From the repository root:

```bash
./build/build-rpm.sh
```

The script reads the version from `build/package-root/DEBIAN/control`. For version 0.3,
it produces these unsigned artifacts in `build/output/`:

- `penterep-tools-0.3-2.noarch.rpm`
- `penterep-tools-0.3-2.src.rpm`

An optional argument selects another output directory. Set `RPM_RELEASE` to a
higher positive integer for RPM-only revisions of the same upstream version:

```bash
RPM_RELEASE=3 ./build/build-rpm.sh ./build/output/upgrade
```

The source RPM contains a rendered spec and all source inputs; rebuilding it
does not require this repository or the build script. Neither command rebuilds
the DEB or modifies its source files. Build output under `build/output/` is ignored by git.

## Publish through git

Ready-to-install DEB and RPM artifacts live directly in `packages/`. Source
RPMs live in [`packages/source/`](../packages/source/); both locations are tracked
in git. The initial artifacts are already in place. For a subsequent build,
verify the artifacts in `build/output/`, then copy the matching binary and source RPM
into their respective directories:

```bash
mkdir -p packages/source
cp build/output/penterep-tools-0.3-2.noarch.rpm packages/penterep-tools-0.3.rpm
cp build/output/penterep-tools-0.3-2.src.rpm packages/source/penterep-tools-0.3.src.rpm
```

Local build filenames retain RPM's version, release and architecture fields.
Published filenames use `penterep-tools-<version>.rpm` to match the DEB naming
pattern; the source archive uses `source/penterep-tools-<version>.src.rpm`.
Renaming does not change metadata: version `0.3`, packaging release `2` and
architecture `noarch` remain inside the RPM.

Use the actual version/release filenames for a new build. Commit the selected
artifacts with the corresponding sources and documentation, then `git push`.
No GitHub Release is required for files committed to the repository. The binary
RPM in `packages/` is for installation; `.src.rpm` in `packages/source/` is for
rebuilding. Changes to repository documentation do not update documentation
inside existing artifacts.

## Runtime dependencies and portability

The artifact is `noarch`: it contains shell/Python scripts and desktop resources,
not compiled applications. Both DEB and RPM use the same `ptvenv` helper with
`#!/usr/bin/python3`, so new environments use the distribution default Python.
The RPM requires `/usr/bin/python3` from a package providing Python ABI 3.10 or
newer. The requirements are bound to the same provider with RPM's `with` operator,
so a parallel interpreter cannot satisfy an outdated default. See the
[RPM dependency documentation](https://rpm.org/docs/latest/manual/boolean_dependencies).

The interpreter's distribution packages must provide `venv`, `ensurepip` and
bootstrap pip wheels. Current `ptlibs` fails under Python 3.9, so systems such
as stock Rocky Linux 9 are rejected before installation. The RPM also requires Bash, coreutils, grep, CA certificates
and sudo. Applications installed later by pip can have their own Python-version
and native-library requirements; the package does not work around incompatibility
by installing another interpreter.

The build uses RPM format 4 and gzip payloads for compatibility with older RPM
readers. The default RPM packaging release is now `2`, so package managers can
upgrade the earlier release that required Python 3.11. The application version
and published filename remain `0.3` and `penterep-tools-0.3.rpm`.

### Existing environments

An RPM update preserves an existing environment and its installed tools. It does
not change the Python interpreter used to create that environment. In particular,
a venv created by the original RPM will still use Python 3.11 after the package
update. Recreating it with the system default is a separate migration: preserve
installed-tool information and configuration first. Do not remove Python 3.11
while that environment or another application still uses it.

## Installation

The common `curl ... | sudo sh` command in the [root README](../README.md)
automatically selects this RPM on supported RPM systems. For a local archive,
use the distribution package manager so dependencies are installed:

```bash
# Fedora / Rocky / Alma / RHEL with the required repositories enabled
sudo dnf install ./packages/penterep-tools-0.3.rpm

# openSUSE
sudo zypper install --allow-unsigned-rpm ./packages/penterep-tools-0.3.rpm
```

The first installation and subsequent package updates need network access for
pip and the `ptmanager` tool list. `scripts/install.sh` selects `dnf` for the
Fedora/RHEL family and `zypper` for openSUSE/SUSE using `os-release`. Its `RPM_URL`
must point to the binary RPM published alongside the script. The zypper command
allows the currently unsigned local RPM without disabling repository signature
checks; see the [zypper manual](https://github.com/openSUSE/zypper/blob/master/doc/zypper.8.txt).

## Lifecycle and shared implementation

The build prepares RPM scriptlets from the existing sources:

| RPM stage | Implementation | Result |
| --- | --- | --- |
| `%post` | `build/package-root/DEBIAN/postinst` embedded in the RPM | Create/reuse the environment, install/upgrade `ptmanager`, register tools. |
| `%postun`, remaining package count greater than zero | `build/rpm/postun-prefix.sh` | Return without deleting state during an upgrade/reinstall. |
| `%postun`, remaining package count zero | Prefix followed by embedded `build/package-root/DEBIAN/postrm` with action `remove` | Remove managed launchers, desktop entries and application state. |

Scriptlets are embedded because `%postun` runs after package-owned files are
removed. Do not replace it with a call to a helper that has just been deleted.
The DEB's legacy 0.2 recovery code remains in the shared sources; there is no RPM
0.2 migration. Changes to the shared lifecycle must be tested for both formats.

A final RPM removal deletes `/opt/penterep-tools`, including all installed tools
and data inside it. Home directories are not modified by package cleanup.
Removing individual tools through `ptmanager` is a different operation, described
in [Removal and user configuration](packaging.md#removal-and-user-configuration).

Unlike dpkg configuration state, a failed RPM `%post` is not automatically queued
for retry. Inspect installation output and verify `ptmanager --help` afterward.
After correcting the cause, reinstall the same local RPM to rerun setup:

```bash
sudo rpm -Uvh --replacepkgs ./packages/penterep-tools-0.3.rpm
```

## Verification

Inspect the package and embedded scriptlets before a release:

```bash
rpm -qpi build/output/penterep-tools-0.3-2.noarch.rpm
rpm -qpl build/output/penterep-tools-0.3-2.noarch.rpm
rpm -qpR build/output/penterep-tools-0.3-2.noarch.rpm
rpm -qp --scripts build/output/penterep-tools-0.3-2.noarch.rpm
```

`tests/rpm-smoke.sh` installs real artifacts, upgrades to a higher release,
reinstalls, checks registration/unregistration and erases the package. It also
checks preservation of runtime state on upgrades and of unrelated files and home
configuration on removal. It creates a harmless local command fixture; it does
not run a scanning tool. The test refuses to run outside a container.

Build releases 2 and 3 as shown above, then run in disposable containers with
network access. For example, from the repository root:

```bash
podman run --rm -v "$PWD:/src:ro,Z" docker.io/library/fedora:43 \
    /bin/bash /src/tests/rpm-smoke.sh \
    /src/build/output/penterep-tools-0.3-2.noarch.rpm \
    /src/build/output/upgrade/penterep-tools-0.3-3.noarch.rpm
```

The same lifecycle test accepts
`registry.opensuse.org/opensuse/tumbleweed:latest`; it selects dnf or zypper.
`tests/rpm-reject-old-python.sh` verifies that Rocky Linux 9 is rejected before
installation rather than fetching a parallel interpreter.
It accepts unsigned local artifacts for testing. These container checks cover
package lifecycle and dependency resolution, not interactive desktop rendering
or every Penterep tool on every architecture.

The system-Python RPM is checked using the same noarch artifact across the
container images below. The test also verifies that the venv interpreter matches
`/usr/bin/python3` and that no version-specific Python dependency is declared:

| Container image | Result |
| --- | --- |
| `docker.io/library/fedora:43` | Passed |
| `docker.io/library/rockylinux:9` | Rejected before installation: default Python 3.9 |
| `registry.opensuse.org/opensuse/tumbleweed:latest` | Passed |

The tests resolved dependencies through each distribution's package manager and
installed the published `ptmanager` through pip on supported systems. A separate
temporary venv using the host's default Python 3.15 also passed ptmanager startup
and `pip check`; this was not a full package lifecycle test. RHEL, AlmaLinux, openSUSE Leap
and non-x86_64 hosts have not been independently tested here.

The packaging repository is licensed under GPL version 3 only (`GPL-3.0-only`).
The binary RPM installs the [license text](../LICENSE) as an RPM license file;
the source RPM includes it in the source archive. Separately downloaded Python
packages retain their own licenses. Signing and publication of release artifacts
are not performed by the build script.

References: [RPM scriptlet semantics](https://rpm.org/docs/latest/manual/scriptlet_expansion),
[RPM spec format](https://rpm.org/docs/latest/manual/spec.html),
[Python on RHEL 9](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/9/html/installing_and_using_dynamic_programming_languages/assembly_installing-and-using-python_installing-and-using-dynamic-programming-languages).
