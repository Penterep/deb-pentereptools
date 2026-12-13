"""Exercise the bootstrap shell without root, network or package installation."""
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest


INSTALLER = Path(__file__).resolve().parents[1] / "scripts/install.sh"
MOCK = r'''
import json
import os
from pathlib import Path
import signal
import sys

command = Path(sys.argv[0]).name
args = sys.argv[1:]
with open(os.environ["TEST_LOG"], "a") as log:
    log.write(json.dumps({"command": command, "args": args,
                          "frontend": os.environ.get("DEBIAN_FRONTEND")}) + "\n")
if command == "id":
    print(os.environ.get("TEST_UID", "0"))
elif command == "curl":
    Path(args[args.index("-o") + 1]).write_bytes(b"local test archive")
    if os.environ.get("TEST_SIGNAL"):
        os.kill(os.getppid(), signal.SIGTERM)
    sys.exit(int(os.environ.get("TEST_DOWNLOAD_STATUS", "0")))
else:
    archive = Path(args[-1])
    assert archive.read_bytes() == b"local test archive"
    assert archive.stat().st_mode & 0o777 == 0o644
    sys.exit(int(os.environ.get("TEST_INSTALL_STATUS", "0")))
'''


class InstallerTests(unittest.TestCase):
    def run_installer(self, identity='ID=debian\n', *, fallback=None,
                      managers=("apt-get", "dnf", "zypper"), missing=(),
                      overrides=None, piped=False):
        with tempfile.TemporaryDirectory(prefix="penterep-installer-test-") as temp:
            root = Path(temp)
            bin_dir = root / "bin"
            bin_dir.mkdir()
            for name in ("id", "curl", *managers):
                if name in missing:
                    continue
                command = bin_dir / name
                command.write_text(f"#!{sys.executable}\n" + MOCK)
                command.chmod(0o755)
            for name in ("mktemp", "chmod", "rm"):
                (bin_dir / name).symlink_to(shutil.which(name))
            etc_release = root / "etc-os-release"
            lib_release = root / "lib-os-release"
            if identity is not None:
                etc_release.write_text(identity)
            if fallback is not None:
                lib_release.write_text(fallback)
            # Substitute only filesystem fixtures, keeping production detection
            # and command dispatch unchanged; no production test override needed.
            script = INSTALLER.read_text().replace(
                "/etc/os-release", str(etc_release)
            ).replace("/usr/lib/os-release", str(lib_release)).replace(
                "/tmp/penterep-tools.", str(root / "penterep-tools.")
            )
            script_path = root / "install.sh"
            script_path.write_text(script)
            log = root / "calls.jsonl"
            env = {"PATH": str(bin_dir), "TEST_LOG": str(log), **(overrides or {})}
            result = subprocess.run(
                ["/bin/sh"] if piped else ["/bin/sh", str(script_path)],
                input=script if piped else "", env=env, text=True,
                capture_output=True, timeout=10,
            )
            calls = [json.loads(line) for line in log.read_text().splitlines()]
            self.assertEqual(list(root.glob("penterep-tools.*")), [], "archive leaked")
            return result, calls

    def test_distribution_routing(self):
        cases = [
            ('ID=debian\n', "apt-get", "deb"),
            ('ID=ubuntu\nID_LIKE=debian\n', "apt-get", "deb"),
            ('ID=linuxmint\nID_LIKE="ubuntu debian"\n', "apt-get", "deb"),
            ('ID=kali\nID_LIKE=debian\n', "apt-get", "deb"),
            ('ID=fedora\n', "dnf", "rpm"),
            ('ID=rocky\nID_LIKE="rhel centos fedora"\n', "dnf", "rpm"),
            ('ID=almalinux\n', "dnf", "rpm"),
            ('ID=rhel\n', "dnf", "rpm"),
            ('ID=ol\n', "dnf", "rpm"),
            ('ID=opensuse-tumbleweed\nID_LIKE="opensuse suse"\n', "zypper", "rpm"),
            ('ID=opensuse-leap\n', "zypper", "rpm"),
            ('ID=sles\n', "zypper", "rpm"),
            ('ID=custom\nID_LIKE="suse fedora"\n', "zypper", "rpm"),
            ('ID=fedora\nID_LIKE=debian\n', "dnf", "rpm"),
        ]
        for identity, manager, suffix in cases:
            with self.subTest(identity=identity):
                result, calls = self.run_installer(identity, piped=True)
                self.assertEqual(result.returncode, 0, result.stderr)
                download = next(c for c in calls if c["command"] == "curl")
                archive_name = ("penterep-tools-0.3.deb" if suffix == "deb"
                                else "penterep-tools-0.3.rpm")
                self.assertEqual(download["args"][1],
                                 "https://raw.githubusercontent.com/Penterep/"
                                 "deb-pentereptools/main/packages/" + archive_name)
                install = calls[-1]
                self.assertEqual(install["command"], manager)
                self.assertTrue(install["args"][-1].endswith("." + suffix))
                expected = (["--non-interactive", "install", "--allow-unsigned-rpm"]
                            if manager == "zypper" else ["install", "-y"])
                self.assertEqual(install["args"][:-1], expected)
                self.assertEqual(install["frontend"],
                                 "noninteractive" if manager == "apt-get" else None)

    def test_fallback_os_release(self):
        result, calls = self.run_installer(None, fallback='ID=fedora\n')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(calls[-1]["command"], "dnf")

    def test_etc_os_release_takes_precedence(self):
        result, calls = self.run_installer('ID=debian\n', fallback='ID=fedora\n')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(calls[-1]["command"], "apt-get")

    def test_failures_before_download(self):
        cases = [
            ({"identity": None}, "os-release is missing"),
            ({"identity": 'ID=arch\n'}, "Unsupported system"),
            ({"identity": ''}, "Unsupported system"),
            ({"identity": 'ID=fedora\n', "managers": ("apt-get",)}, "missing: dnf"),
            ({"identity": 'ID=sles\n', "managers": ("dnf",)}, "missing: zypper"),
            ({"managers": ("dnf",)}, "missing: apt-get"),
            ({"missing": ("curl",)}, "missing: curl"),
            ({"overrides": {"TEST_UID": "1000"}}, "with sudo"),
        ]
        for kwargs, error in cases:
            with self.subTest(error=error, kwargs=kwargs):
                result, calls = self.run_installer(**kwargs)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(error, result.stderr)
                self.assertEqual([c["command"] for c in calls], ["id"])

    def test_failed_download_is_not_installed(self):
        result, calls = self.run_installer(overrides={"TEST_DOWNLOAD_STATUS": "22"})
        self.assertEqual(result.returncode, 22)
        self.assertEqual(calls[-1]["command"], "curl")

    def test_package_manager_failure_propagates(self):
        for identity in ('ID=debian\n', 'ID=fedora\n', 'ID=sles\n'):
            with self.subTest(identity=identity):
                result, _ = self.run_installer(identity,
                                              overrides={"TEST_INSTALL_STATUS": "42"})
                self.assertEqual(result.returncode, 42)

    def test_termination_cleans_download(self):
        result, calls = self.run_installer(overrides={"TEST_SIGNAL": "1"})
        self.assertEqual(result.returncode, 143)
        self.assertEqual(calls[-1]["command"], "curl")


if __name__ == "__main__":
    unittest.main()
