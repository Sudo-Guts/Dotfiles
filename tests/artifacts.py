#!/usr/bin/env python3
"""C4: archivos de prueba, descargas/activacion simuladas, diario C3 real."""
import hashlib
import io
import os
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import tarfile
import tempfile
import unittest
import zipfile

ROOT = Path(__file__).resolve().parents[1]
ARCHIVE = ROOT / "lib/archive.py"
BASH = shutil.which("bash")
MV = shutil.which("mv")


class ArchiveTests(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory(prefix="dotfiles-archive-")
        self.addCleanup(work.cleanup)
        self.base = Path(work.name)
        self.out = self.base / "out"
        self.out.mkdir()

    def command(self, *args, ok=True):
        p = subprocess.run([sys.executable, str(ARCHIVE), *map(str, args)], capture_output=True, text=True)
        self.assertEqual(p.returncode == 0, ok, p.stdout + p.stderr)
        return p

    def test_valid_tar_and_zip(self):
        archive = self.base / "valid.tar"
        with tarfile.open(archive, "w") as t:
            data = b"example"
            info = tarfile.TarInfo("root/bin/file")
            info.size, info.mode = len(data), 0o755
            t.addfile(info, io.BytesIO(data))
            link = tarfile.TarInfo("root/bin/link")
            link.type, link.linkname = tarfile.SYMTYPE, "file"
            t.addfile(link)
        self.command("extract", archive, self.out, "tar", "root")
        self.assertEqual((self.out / "bin/link").read_bytes(), data)
        self.assertTrue((self.out / "bin/link").is_symlink())
        out = self.base / "zip-out"
        out.mkdir()
        archive = self.base / "valid.zip"
        with zipfile.ZipFile(archive, "w") as z:
            z.writestr("bin/file", data)
        self.command("extract", archive, out, "zip", "-")
        self.assertEqual((out / "bin/file").read_bytes(), data)

    def test_internal_link_chain(self):
        archive = self.base / "chain.tar"
        with tarfile.open(archive, "w") as t:
            info = tarfile.TarInfo("lib/real/data")
            info.size = 4
            t.addfile(info, io.BytesIO(b"safe"))
            for name, target in (("lib/current", "real"), ("bin/data", "../lib/current/data")):
                info = tarfile.TarInfo(name)
                info.type, info.linkname = tarfile.SYMTYPE, target
                t.addfile(info)
        self.command("extract", archive, self.out, "tar", "-")
        self.assertEqual((self.out / "bin/data").read_bytes(), b"safe")
        self.assertEqual((self.out / "bin/data").resolve(), self.out / "lib/real/data")

    def test_per_artifact_limits(self):
        archive = self.base / "limits.tar"
        with tarfile.open(archive, "w") as t:
            for name in ("one", "two", "three"):
                info = tarfile.TarInfo(name)
                info.size = 1
                t.addfile(info, io.BytesIO(b"x"))
        self.command("extract", archive, self.out, "tar", "-", 2, 3, ok=False)
        self.command("extract", archive, self.out, "tar", "-", 3, 2, ok=False)
        self.command("extract", archive, self.out, "tar", "-", 100001, 3, ok=False)
        self.assertFalse(list(self.out.iterdir()))
        self.command("extract", archive, self.out, "tar", "-", 3, 3)
        self.assertEqual(len(list(self.out.iterdir())), 3)

    def test_vscode_sandbox_remains_unprivileged(self):
        archive = self.base / "code.tar"
        with tarfile.open(archive, "w") as t:
            info = tarfile.TarInfo("VSCode-linux-x64/chrome-sandbox")
            info.mode = 0o4755
            info.size = 4
            t.addfile(info, io.BytesIO(b"test"))
        self.command("extract", archive, self.out, "tar", "VSCode-linux-x64", ok=False)
        self.assertFalse(list(self.out.iterdir()))
        self.command("extract", archive, self.out, "tar", "VSCode-linux-x64", 20000, 4294967296, "vscode")
        self.assertEqual((self.out / "chrome-sandbox").stat().st_mode & 0o7777, 0o755)

    def test_invalid_archive_names_and_structure(self):
        for name in ("../invalid", "/invalid", "root/../invalid"):
            with self.subTest(name=name):
                archive = self.base / "invalid.tar"
                with tarfile.open(archive, "w") as t:
                    info = tarfile.TarInfo(name)
                    info.size = 0
                    t.addfile(info)
                self.command("extract", archive, self.out, "tar", "-", ok=False)
                self.assertFalse(list(self.out.iterdir()))
        archive = self.base / "invalid.zip"
        with zipfile.ZipFile(archive, "w") as z:
            z.writestr("../invalid", "")
        self.command("extract", archive, self.out, "zip", "-", ok=False)
        self.assertFalse(list(self.out.iterdir()))

    def test_corrupt_archive_and_elf_architecture(self):
        bad = self.base / "bad"
        bad.write_bytes(b"not an archive")
        self.command("extract", bad, self.out, "tar", "-", ok=False)
        self.command("extract", bad, self.out, "zip", "-", ok=False)
        header = bytearray(20)
        header[:6] = b"\x7fELF\x02\x01"
        struct.pack_into("<H", header, 18, 62)
        bad.write_bytes(header)
        self.command("elf", bad, "x86_64")
        self.command("elf", bad, "aarch64", ok=False)

    def test_desktop_paths(self):
        out = self.base / "kitty.desktop"
        self.command("desktop", out, "/home/space name/kitty", "/home/space name/icon.png")
        self.assertIn('Exec="/home/space name/kitty"\n', out.read_text())
        if shutil.which("desktop-file-validate"):
            subprocess.run(["desktop-file-validate", str(out)], check=True)


class ActivationTests(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory(prefix="dotfiles-artifact-")
        self.addCleanup(work.cleanup)
        self.base = Path(work.name)
        self.repo = self.base / "repo"
        self.repo.mkdir()
        for name in ("bin", "lib", "setup", "config"):
            shutil.copytree(ROOT / name, self.repo / name)
        self.home = self.base / "home con espacios"
        self.home.mkdir()
        self.bin = self.base / "bin"
        self.bin.mkdir()
        self.state = self.base / "state/dotfiles"
        self.env = {k: v for k, v in os.environ.items() if not k.startswith(("DOTFILES_", "GIT_", "TEST_"))}
        self.env.update(HOME=str(self.home), XDG_CONFIG_HOME=str(self.base / "config"),
                        XDG_DATA_HOME=str(self.base / "data"), XDG_STATE_HOME=str(self.state.parent),
                        XDG_CACHE_HOME=str(self.base / "cache"), PATH=f"{self.bin}:{os.environ['PATH']}",
                        DOTFILES_ALLOW_ROOT="1", DOTFILES_UPDATE="1", GIT_CONFIG_NOSYSTEM="1")
        self.root = self.home / ".local/opt/dotfiles-artifacts/serie"
        self.active = self.root / "active"
        self.alias = self.home / ".local/bin/serie"
        self.script = '''
source "$1/lib/common.sh"
source "$1/lib/platform.sh"
source "$1/lib/state.sh"
source "$1/lib/links.sh"
source "$1/lib/artifacts.sh"
# Solo en esta prueba aislada: sustituir verificacion de ELF por un payload
# de texto. El extractor, SHA, publicacion, huellas y restore son reales.
dotfiles_artifact_payload_check() { [[ "$(cat "$2/serie")" == "$3" ]] || die "version fixture incorrecta"; }
dotfiles_artifact_install serie
'''
        self.executable("curl", '''
dest=""
while (( $# )); do
    if [[ "$1" == -o ]]; then shift; dest="$1"; fi
    shift
done
if [[ "${TEST_FAIL_DOWNLOAD:-0}" == 1 ]]; then printf partial > "$dest"; exit 27; fi
cp -- "$TEST_ARCHIVE" "$dest"
if [[ "${TEST_BAD_HASH:-0}" == 1 ]]; then printf x | dd of="$dest" bs=1 count=1 conv=notrunc status=none; fi
''')
        self.catalog = self.repo / "setup/artifacts.conf"
        self.original_catalog = self.catalog.read_text()

    def executable(self, name, body):
        path = self.bin / name
        path.write_text("#!/usr/bin/env bash\nset -eu\n" + body)
        path.chmod(0o755)

    def fixture(self, version):
        archive = self.base / ("asset-" + version + ".tar")
        with tarfile.open(archive, "w") as t:
            data = version.encode()
            info = tarfile.TarInfo("serie")
            info.size, info.mode = len(data), 0o755
            t.addfile(info, io.BytesIO(data))
        row = f"serie|{version}|{os.uname().machine}|https://github.com/fixture/serie/releases/download/v{version}/asset.tar|{hashlib.sha256(archive.read_bytes()).hexdigest()}|tar|-|-|{archive.stat().st_size}\n"
        self.catalog.write_text(self.original_catalog + row)
        self.env.update(TEST_ARCHIVE=str(archive), SERIE_VERSION="v" + version)

    def run_install(self, ok=True, **env):
        p = subprocess.run([BASH, "-c", self.script, "fixture", str(self.repo)], env=self.env | env,
                           cwd=self.repo, capture_output=True, text=True, timeout=90)
        self.assertEqual(p.returncode == 0, ok, p.stdout + p.stderr)
        return p.stdout + p.stderr

    def cli(self, *args, ok=(0,)):
        p = subprocess.run([BASH, str(self.repo / "bin/dotfiles"), *args], env=self.env,
                           cwd=self.repo, capture_output=True, text=True, timeout=90)
        self.assertIn(p.returncode, ok, p.stdout + p.stderr)
        return p.stdout + p.stderr

    def records(self):
        return sorted((self.state / "backups").glob("[0-9]*"))

    def active_value(self):
        return (self.active / "payload/serie").read_text()

    def test_hash_download_and_reuse(self):
        self.fixture("1.0.0")
        self.assertIn("Descarga incompleta", self.run_install(False, TEST_FAIL_DOWNLOAD="1"))
        self.assertFalse(self.active.exists())
        self.assertIn("SHA-256 incorrecto", self.run_install(False, TEST_BAD_HASH="1"))
        self.assertFalse(self.active.exists())
        self.run_install()
        self.assertEqual(self.active_value(), "1.0.0")
        old = [p.name for p in self.records()]
        self.run_install(TEST_FAIL_DOWNLOAD="1")
        self.assertEqual([p.name for p in self.records()], old)
        self.assertEqual(self.active_value(), "1.0.0")

    def test_upgrade_failure_and_restore_old_revision(self):
        self.fixture("1.0.0")
        self.run_install()
        self.fixture("2.0.0")
        self.assertIn("SHA-256 incorrecto", self.run_install(False, TEST_BAD_HASH="1"))
        self.assertEqual(self.active_value(), "1.0.0")
        self.executable("mv", f'''
if [[ "${{TEST_FAIL_ACTIVE:-0}}" == 1 && "${{@: -2:1}}" == */active.backup.*/next && "${{@: -1}}" == */active ]]; then exit 27; fi
exec "{MV}" "$@"
''')
        self.run_install(False, TEST_FAIL_ACTIVE="1")
        self.assertEqual(self.active_value(), "1.0.0")
        self.run_install()
        self.assertEqual(self.active_value(), "2.0.0")
        record = self.records()[-1]
        self.cli("restore", record.name, "--dry-run")
        self.cli("restore", record.name)
        self.assertEqual(self.active_value(), "1.0.0")
        self.assertTrue(self.alias.is_symlink())

    def test_foreign_destinations_and_drift_not_modified(self):
        self.fixture("1.0.0")
        self.alias.parent.mkdir(parents=True)
        self.alias.write_text("personal\n")
        output = self.run_install(False)
        self.assertIn("Destino de artefacto ajeno", output)
        self.assertEqual(self.alias.read_text(), "personal\n")
        self.alias.unlink()
        self.run_install()
        self.alias.unlink()
        self.alias.write_text("cambio posterior\n")
        self.assertIn("Activador modificado", self.run_install(False))
        self.assertEqual(self.alias.read_text(), "cambio posterior\n")

    def test_payload_drift_and_plan_read_only(self):
        self.fixture("1.0.0")
        self.run_install()
        def snapshot():
            return {str(p): (p.lstat().st_mode, p.lstat().st_mtime_ns,
                             os.readlink(p) if p.is_symlink() else p.read_bytes() if p.is_file() else None)
                    for p in self.base.rglob("*")}
        before = snapshot()
        result = self.cli("plan", ok=(0, 1))
        self.assertIn("serie: recibo C4 1.0.0", result)
        self.assertEqual(snapshot(), before)
        (self.active / "payload/serie").write_text("modificado")
        self.assertIn("Payload modificado", self.run_install(False))

    def test_kitty_existing_launcher_is_never_replaced(self):
        launcher = Path(self.env["XDG_DATA_HOME"]) / "applications/kitty.desktop"
        launcher.parent.mkdir(parents=True)
        launcher.write_text("preferencia personal\n")
        script = self.script.split("# Solo en esta prueba aislada:")[0] + "dotfiles_state_paths\ndotfiles_artifact_paths_preflight kitty 1\n"
        p = subprocess.run([BASH, "-c", script, "fixture", str(self.repo)], env=self.env,
                           cwd=self.repo, capture_output=True, text=True, timeout=90)
        self.assertNotEqual(p.returncode, 0)
        self.assertIn("Destino de artefacto ajeno", p.stderr)
        self.assertEqual(launcher.read_text(), "preferencia personal\n")
        self.assertFalse(self.state.exists())


if __name__ == "__main__":
    unittest.main(verbosity=2)
