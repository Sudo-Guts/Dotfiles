#!/usr/bin/env python3
"""Contrato de aislamiento EDA sin red, sudo ni artefactos de terceros."""
import os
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
        self.assertFalse(list(self.home.iterdir()), "El despacho no debe instalar ni crear estado.")

    def test_child_environment(self):
        payload = Path(self.temp.name) / "payload"
        (payload / "bin").mkdir(parents=True)
        tool = payload / "bin/probe"
        tool.write_text('#!/bin/sh\nprintf "%s\\n" "$PATH" "${LD_LIBRARY_PATH-unset}" "${PYTHONPATH-unset}" "${PDK_ROOT-unset}" "$1"\n')
        tool.chmod(0o755)
        env = dict(self.env, LD_LIBRARY_PATH="/unrelated", PYTHONPATH="/unrelated", PDK_ROOT="/unrelated")
        # No hace falta ejecutar la biblioteca común con LD_LIBRARY_PATH del fixture.
        code = 'source "$1/lib/eda.sh"; dotfiles_eda_exec "$2" probe "arg with spaces"'
        result = subprocess.run(["bash", "-c", code, "bash", str(ROOT), str(payload)],
                                env=env, text=True, capture_output=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines(),
                         [f"{payload}/bin:/usr/bin:/bin", "unset", "unset", "unset", "arg with spaces"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
