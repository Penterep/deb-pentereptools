# Penterep Tools

Install Penterep Tools on Debian/Ubuntu, Fedora/RHEL or openSUSE/SUSE systems.

## Install

With `curl` installed and an internet connection, run:

```bash
curl -fsSL https://github.com/Penterep/deb-pentereptools/raw/main/scripts/install.sh | sudo sh
```

The installer automatically selects the DEB or RPM package for your system.

## Use

List available tools:

```bash
ptmanager --tools-list
```

Install all available tools:

```bash
ptmanager --tools-install
```

## Documentation

- [Package behavior, DEB builds and maintenance](docs/packaging.md)
- [RPM requirements, builds and tested systems](docs/rpm.md)

Licensed under [GPL-3.0-only](LICENSE).
