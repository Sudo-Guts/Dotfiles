#!/usr/bin/env python3
"""Fixtures de validación de reportes, NO ejecuciones físicas."""
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class PhysicalReportsTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="guts-reports-")
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        for dirname in ("results", "reports", "logs"):
            setattr(self, dirname, self.root / dirname / "sky130hd/counter/base")
            getattr(self, dirname).mkdir(parents=True)
        for suffix in ("gds", "v", "odb", "sdc", "spef"):
            (self.results / f"6_final.{suffix}").write_text("fixture")
        (self.logs / "6_report.log").write_text("fixture")
        (self.reports / "6_drc.lyrdb").write_text("<report-database><items/></report-database>")
        (self.logs / "6_drc.log").write_text("Total violations: 0")
        (self.reports / "6_lvs.lvsdb").write_text("fixture")
        (self.logs / "6_lvs.log").write_text("INFO : Congratulations! Netlists match.")

    def run_check(self, platform="sky130hd"):
        return subprocess.run([sys.executable, str(ROOT / "tests/physical-reports.py"),
                               str(self.root), platform], text=True, capture_output=True)

    def test_report_contract(self):
        result = self.run_check()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("Pendiente:", result.stdout)

    def test_gf180_placeholder_rejected(self):
        result = self.run_check("gf180")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Sin deck", result.stderr)

    def test_drc_placeholder_and_violation_rejected(self):
        report = self.reports / "6_drc.lyrdb"
        for contents in ("DRC not supported on this platform", "<report-database/>",
                         "<report-database><items><item/></items></report-database>"):
            report.write_text(contents)
            self.assertNotEqual(self.run_check().returncode, 0)

    def test_lvs_mismatch_and_missing_sta_data_rejected(self):
        log = self.logs / "6_lvs.log"
        log.write_text("INFO : Congratulations! Netlists match.\nERROR : Netlists don't match")
        self.assertNotEqual(self.run_check().returncode, 0)
        log.write_text("INFO : Congratulations! Netlists match.")
        (self.results / "6_final.spef").unlink()
        self.assertNotEqual(self.run_check().returncode, 0)


if __name__ == "__main__":
    unittest.main(verbosity=2)
