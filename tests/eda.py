#!/usr/bin/env python3
"""Contrato de aislamiento EDA sin red, sudo ni artefactos de terceros."""
import io
import os
import shutil
import tarfile
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class EdaTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="guts-eda-")
        self.addCleanup(self.temp.cleanup)
        self.home = Path(self.temp.name) / "home"
        self.home.mkdir()
        self.env = dict(os.environ, HOME=str(self.home),
                        XDG_STATE_HOME=str(self.home / "state"),
                        XDG_CONFIG_HOME=str(self.home / "config"),
                        XDG_DATA_HOME=str(self.home / "data"),
                        XDG_CACHE_HOME=str(self.home / "cache"))

    def cli(self, *args):
        return subprocess.run(["bash", str(ROOT / "bin/dotfiles"), "eda", *args],
                              env=self.env, text=True, capture_output=True)

    def test_unknown_tool_and_missing_provider(self):
        self.assertNotEqual(self.cli("unknown").returncode, 0)
        self.assertNotEqual(self.cli("yosys", "-V").returncode, 0)
        for tool in ("openroad", "sta"):
            result = self.cli(tool, "-version")
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("pendiente", result.stderr)
        for module in ("openroad", "vlsi-signoff"):
            result = subprocess.run(["bash", str(ROOT / "setup/modules" / (module + ".sh"))],
                                    env=self.env, text=True, capture_output=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("pendiente", result.stderr)
        self.assertNotEqual(self.cli("pdk-tool", "unknown", "magic").returncode, 0)
        self.assertNotEqual(self.cli("netgen").returncode, 0)
        self.assertFalse(list(self.home.iterdir()), "El despacho no debe instalar ni crear estado.")

    def test_child_environment(self):
        payload = Path(self.temp.name) / "payload"
        (payload / "bin").mkdir(parents=True)
        tool = payload / "bin/probe"
        tool.write_text('#!/bin/sh\nprintf "%s\\n" "$PATH" "${LD_LIBRARY_PATH-unset}" "${PYTHONPATH-unset}" "${PDK_ROOT-unset}" "$PYTHONDONTWRITEBYTECODE" "$1"\n')
        tool.chmod(0o755)
        env = dict(self.env, LD_LIBRARY_PATH="/unrelated", PYTHONPATH="/unrelated", PDK_ROOT="/unrelated", PYTHONDONTWRITEBYTECODE="")
        # No hace falta ejecutar la biblioteca común con LD_LIBRARY_PATH del fixture.
        code = 'source "$1/lib/eda.sh"; dotfiles_eda_exec "$2" probe "arg with spaces"'
        result = subprocess.run(["bash", "-c", code, "bash", str(ROOT), str(payload)],
                                env=env, text=True, capture_output=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines(),
                         [f"{payload}/bin:/usr/bin:/bin", "unset", "unset", "unset", "1", "arg with spaces"])

    def test_python_import_does_not_mutate_payload(self):
        payload = Path(self.temp.name) / "payload"
        (payload / "bin").mkdir(parents=True)
        (payload / "bin/probe_module.py").write_text("VALUE = 42\n")
        probe = payload / "bin/probe"
        probe.write_text("#!/usr/bin/python3\nimport probe_module\nassert probe_module.VALUE == 42\n")
        probe.chmod(0o755)
        code = 'source "$1/lib/eda.sh"; dotfiles_eda_exec "$2" probe'
        result = subprocess.run(["bash", "-c", code, "bash", str(ROOT), str(payload)],
                                env=self.env, text=True, capture_output=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse(list(payload.rglob("__pycache__")))

    @unittest.skipUnless(shutil.which("zstd"), "zstd no disponible")
    def test_pdk_union_and_duplicate_rejection(self):
        root = Path(self.temp.name)
        def asset(name, files):
            tar = root / (name + ".tar")
            with tarfile.open(tar, "w") as stream:
                for path, data in files:
                    info = tarfile.TarInfo(path)
                    info.size = len(data)
                    stream.addfile(info, io.BytesIO(data))
            archive = tar.with_suffix(".tar.zst")
            subprocess.run(["zstd", "-q", str(tar), "-o", str(archive)], check=True)
            return archive
        first = asset("common", [("sky130A/tech", b"A"), ("sky130B/tech", b"B")])
        second = asset("cells", [("sky130A/cell", b"C"), ("sky130B/cell", b"D")])
        duplicate = asset("repeat", [("sky130A/tech", b"X")])
        def extract(dst, *files):
            dst.mkdir()
            return subprocess.run(["python3", str(ROOT / "lib/archive.py"), "extract-pdk",
                                   str(dst), "pdk-sky130", "100", "1048576", *map(str, files)],
                                  capture_output=True, text=True)
        good = root / "good"
        result = extract(good, first, second)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((good / "sky130A/cell").read_bytes(), b"C")
        result = extract(root / "bad", first, duplicate)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("duplicado", result.stderr)

    def test_pdk_lock_rejects_modified_catalog(self):
        repo = Path(self.temp.name) / "repo"
        for name in ("lib", "setup"):
            shutil.copytree(ROOT / name, repo / name)
        lock = repo / "setup/pdk-assets.conf"
        code = 'source "$1/lib/common.sh"; source "$1/lib/artifacts.sh"; dotfiles_artifact_catalog pdk-gf180 x86_64'
        def catalog():
            return subprocess.run(["bash", "-c", code, "bash", str(repo)], env=self.env,
                                  capture_output=True, text=True)
        self.assertEqual(catalog().returncode, 0)
        lock.write_text(lock.read_text().replace("170754352", "170754353"))
        self.assertNotEqual(catalog().returncode, 0)


if __name__ == "__main__":
    unittest.main(verbosity=2)
