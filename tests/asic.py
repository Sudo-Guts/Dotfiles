#!/usr/bin/env python3
"""Pruebas de la interfaz ASIC sin proveedores ni red."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class AsicTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="guts-asic-")
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.project = self.root / "project con espacios"
        self.asic = self.project / "ASIC"
        shutil.copytree(ROOT / "templates/ASIC", self.asic)
        (self.project / "RTL").mkdir()
        shutil.copyfile(ROOT / "tests/vlsi/counter.v", self.project / "RTL/counter.v")
        self.probe = self.root / "tool con espacios"
        self.log = self.root / "invocation"
        self.probe.write_text('#!/bin/sh\nprintf "%s\\n" "$@" > "$PROBE_LOG"\n')
        self.probe.chmod(0o755)
        self.env = dict(os.environ, PROBE_LOG=str(self.log))

    def make(self, *args):
        return subprocess.run(["make", "-C", str(self.asic), f"DOTFILES={self.probe}", *args],
                              env=self.env, text=True, capture_output=True)

    def no_side_effects(self):
        self.assertFalse(self.log.exists())
        self.assertEqual(sorted(p.name for p in (self.asic / "build").iterdir()), [".gitignore"])

    def test_help_and_all_physical_gates(self):
        self.assertEqual(self.make("help").returncode, 0)
        for goal in ("floorplan", "place", "placement", "cts", "route", "routing", "sta", "drc", "lvs", "gds", "gdsii", "all"):
            with self.subTest(goal=goal):
                result = self.make(goal)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("gate OpenROAD", result.stderr)
                self.no_side_effects()

    def test_invalid_technology_and_source(self):
        self.assertNotEqual(self.make("lint", "TECHNOLOGY=other").returncode, 0)
        self.assertNotEqual(self.make("lint", "PDK_VARIANT=gf180mcuD").returncode, 0)
        outside = self.root / "external.v"
        outside.write_text("module x; endmodule\n")
        for source in (str(outside), "../../external.v", "../RTL/alias.v"):
            (self.project / "RTL/alias.v").unlink(missing_ok=True)
            (self.project / "RTL/alias.v").symlink_to(outside)
            (self.asic / "rtl_files.txt").write_text(source + "\n")
            self.assertNotEqual(self.make("lint").returncode, 0)
            self.no_side_effects()

    def test_lint_dispatch_and_unique_builds(self):
        for _ in range(2):
            result = self.make("lint")
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(self.log.read_text().splitlines(),
                             ["eda", "verilator", "--lint-only", "--top-module", "counter",
                              str(self.project / "RTL/counter.v")])
        self.assertEqual(len(list((self.asic / "build/gf180").iterdir())), 2)

    def test_clean_archives_only_explicit_managed_run(self):
        self.assertNotEqual(self.make("clean").returncode, 0)
        self.no_side_effects()
        self.assertEqual(self.make("lint").returncode, 0)
        base = self.asic / "build/gf180"
        run = next(base.iterdir())
        (run / "result").write_text("keep")
        unrelated = base / "lint-12345678"
        unrelated.mkdir()
        (unrelated / "result").write_text("unrelated")
        for bad in ("../outside", unrelated.name):
            self.assertNotEqual(self.make("clean", f"RUN={bad}").returncode, 0)
        self.assertEqual(self.make("clean", f"RUN={run.name}").returncode, 0)
        self.assertFalse(run.exists())
        archive = self.asic / "build/archive/gf180" / run.name / "run"
        self.assertEqual((archive / "result").read_text(), "keep")
        self.assertEqual((unrelated / "result").read_text(), "unrelated")
        self.assertNotEqual(self.make("clean", f"RUN={run.name}").returncode, 0)

    def test_gui_dispatch_and_rejects_external_view(self):
        self.assertEqual(self.make("lint").returncode, 0)
        run = next((self.asic / "build/gf180").iterdir())
        file = run / "counter.vcd"
        file.write_text("fixture")
        self.assertEqual(self.make("gui", f"RUN={run.name}", "VIEW=counter.vcd").returncode, 0)
        self.assertEqual(self.log.read_text().splitlines(), ["eda", "gtkwave", str(file)])
        external = self.root / "outside.gds"
        external.touch()
        (run / "alias.gds").symlink_to(external)
        self.assertNotEqual(self.make("gui", f"RUN={run.name}", "VIEW=alias.gds").returncode, 0)
        self.assertEqual(self.log.read_text().splitlines(), ["eda", "gtkwave", str(file)])

    def test_build_symlink_preserved(self):
        (self.asic / "build").rename(self.asic / "old-build")
        target = self.root / "unrelated"
        target.mkdir()
        (self.asic / "build").symlink_to(target, target_is_directory=True)
        self.assertNotEqual(self.make("lint").returncode, 0)
        self.assertEqual(list(target.iterdir()), [])
        self.assertFalse(self.log.exists())


if __name__ == "__main__":
    unittest.main(verbosity=2)
