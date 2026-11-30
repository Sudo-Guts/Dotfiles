#!/usr/bin/env python3
"""Pruebas de contrato del laboratorio, sin OpenROAD ni red."""
import importlib.util
import os
from pathlib import Path
import struct
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
LAB = ROOT / "tests/vlsi/direct"
spec = importlib.util.spec_from_file_location("audit_views", LAB / "audit_views.py")
audit = importlib.util.module_from_spec(spec)
spec.loader.exec_module(audit)


def record(kind, dtype, data=b""):
    return struct.pack(">HBB", 4 + len(data), kind, dtype) + data


class DirectTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="guts-direct-")
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)

    def test_gds_names_and_corruption(self):
        path = self.root / "test.gds"
        path.write_bytes(record(6, 6, b"counter\0") + record(4, 0))
        self.assertEqual(audit.gds_names(path), {"counter"})
        for bad in (record(6, 6, b"counter\0"), b"\x00\x03\x06\x06", b"\x00"):
            path.write_bytes(bad)
            with self.assertRaises(ValueError):
                audit.gds_names(path)

    def test_mapped_excluded_and_unknown_cells(self):
        netlist = self.root / "mapped.v"
        netlist.write_text("module counter;\n  sample__a u1 ();\nendmodule\n")
        audit.mapped_cells(netlist, "sample", {"sample__a"}, set())
        with self.assertRaises(ValueError):
            audit.mapped_cells(netlist, "sample", {"sample__a"}, {"sample__a"})
        with self.assertRaises(ValueError):
            audit.mapped_cells(netlist, "sample", {"sample__b"}, set())

    def test_stage_rejects_missing_hash_and_unapproved_tech(self):
        log = self.root / "invoked"
        tool = self.root / "fake"
        tool.write_text(f"#!/bin/sh\ntouch '{log}'\n")
        tool.chmod(0o755)
        env = dict(os.environ, DOTFILES=str(tool), RUN=str(self.root),
                   OPENROAD_EXE=str(tool), OPENROAD_SHA256="0"*64, TECHNOLOGY="gf180")
        for goal in ("floorplan", "all"):
            result = subprocess.run(["make", "-C", str(LAB), goal], env=env,
                                    text=True, capture_output=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("SHA-256", result.stderr)
        result = subprocess.run(["make", "-C", str(LAB), "cts"], env=env | {"TECHNOLOGY": "sky130"},
                                text=True, capture_output=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse(log.exists())
        self.assertEqual(list(self.root.iterdir()), [tool])

    def test_changed_counter_inputs_block_before_eda(self):
        tool = self.root / "tool"
        marker = self.root / "invoked"
        tool.write_text(f"#!/bin/sh\ntouch '{marker}'\n")
        tool.chmod(0o755)
        import hashlib
        digest = hashlib.sha256(tool.read_bytes()).hexdigest()
        inputs = self.root / "run/input"
        inputs.mkdir(parents=True)
        (inputs / "mapped.v").write_text("counter")
        (inputs / "counter.sdc").write_text("clock")
        rows = [f"{hashlib.sha256((inputs / name).read_bytes()).hexdigest()}  input/{name}"
                for name in ("mapped.v", "counter.sdc")]
        (inputs.parent / "input.sha256").write_text("\n".join(rows) + "\n")
        (inputs / "mapped.v").write_text("changed")
        env = dict(os.environ, DOTFILES=str(tool), RUN=str(inputs.parent),
                   OPENROAD_EXE=str(tool), OPENROAD_SHA256=digest, TECHNOLOGY="gf180")
        result = subprocess.run(["make", "-C", str(LAB), "floorplan"], env=env,
                                text=True, capture_output=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("SHA-256 de entradas no coincide", result.stderr)
        self.assertFalse(marker.exists())
        self.assertFalse((inputs.parent / "floorplan").exists())

    def test_reports_reject_false_success(self):
        for stage in ("gds", "drc", "lvs"):
            (self.root / stage).mkdir()
        (self.root / "drc/design.lyrdb").write_text("<report-database><items><item/></items></report-database>")
        (self.root / "lvs/design.lvsdb").write_text("fixture")
        (self.root / "lvs/extracted.cir").write_text("fixture")
        (self.root / "lvs/tool.log").write_text("INFO : Congratulations! Netlists match.\nERROR : Netlists don't match")
        for stage in ("gds", "drc", "lvs"):
            result = subprocess.run([sys.executable, "-B", str(LAB / "check_signoff.py"), str(self.root), stage],
                                    text=True, capture_output=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertFalse((self.root / stage / "CHECKED").exists())

    @unittest.skipUnless(shutil.which("tclsh"), "tclsh no disponible")
    def test_stage_reservation_preserves_previous_results(self):
        code = (f'source {{{LAB / "technology.tcl"}}}\n'
                f'set out [guts::reserve_stage {{{self.root}}} floorplan]\n'
                'set f [open [file join $out result] w]; puts $f keep; close $f\n'
                f'if {{![catch {{guts::reserve_stage {{{self.root}}} floorplan}}]}} {{exit 1}}\n')
        result = subprocess.run(["tclsh"], input=code, text=True, capture_output=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.root / "floorplan/result").read_text(), "keep\n")
        self.assertTrue((self.root / ".floorplan.reserved").is_file())

    @unittest.skipUnless(shutil.which("tclsh"), "tclsh no disponible; auditoría Tcl pendiente")
    def test_tcl_syntax_complete(self):
        for path in [*LAB.glob("*.tcl"), *LAB.glob("*.sdc")]:
            result = subprocess.run(["tclsh"], input=f'set f [open {{{path}}}]; '
                                    'set data [read $f]; close $f; if {![info complete $data]} {exit 1}',
                                    text=True, capture_output=True)
            self.assertEqual(result.returncode, 0, result.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=2)
