#!/usr/bin/env python3
"""Contrato del laboratorio con stubs locales; no descarga ni ejecuta EDA."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


@unittest.skipIf(os.geteuid() == 0, "El laboratorio requiere usuario normal")
class LabTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="guts-lab-")
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name)
        self.repo = self.base / "repo"
        self.script = self.repo / "tests/vlsi/lab.sh"
        self.script.parent.mkdir(parents=True)
        shutil.copyfile(ROOT / "tests/vlsi/lab.sh", self.script)
        (self.repo / "lib").mkdir()
        (self.repo / "bin").mkdir()
        self.home = self.base / "real home"
        self.home.mkdir(mode=0o700)
        self.lab = self.base / "lab con espacios"
        self.lab.mkdir(mode=0o700)
        self.log = self.base / "calls"
        self.env = dict(os.environ, HOME=str(self.home), TEST_LOG=str(self.log))
        self.env.update(XDG_CONFIG_HOME="/unrelated/config", XDG_DATA_HOME="/unrelated/data",
                        XDG_STATE_HOME="/unrelated/state", XDG_CACHE_HOME="/unrelated/cache",
                        XDG_RUNTIME_DIR="/unrelated/runtime", TMPDIR="/unrelated/tmp",
                        GIT_DIR="/unrelated/git", GIT_CONFIG_GLOBAL="/unrelated/gitconfig",
                        DOTFILES_OPERATION="update", DOTFILES_VALIDATE_LIVE_ROOT="/unrelated")
        for name in ("common", "platform", "state", "links", "artifacts"):
            (self.repo / f"lib/{name}.sh").touch()
        (self.repo / "lib/common.sh").write_text('''
probe() {
    printf '%s\\n' "$*" "$HOME" "$XDG_STATE_HOME" "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" \
        "$XDG_CACHE_HOME" "$TMPDIR" "$XDG_RUNTIME_DIR" "${GIT_DIR-unset}" \
        "${GIT_CONFIG_GLOBAL-unset}" "${DOTFILES_OPERATION-unset}" >> "$TEST_LOG"
}
''')
        (self.repo / "lib/artifacts.sh").write_text('''
dotfiles_state_paths() { :; }
dotfiles_artifact_install() { probe prepare "$1"; }
dotfiles_artifact_status() {
    probe verify "$1" "$2"
    ART_INSTALLED="${TEST_PRESENT:-yes}"
    [[ "$ART_INSTALLED" == missing ]] && ART_INSTALLED=""
    return 0
}
''')
        (self.repo / "bin/dotfiles").write_text('''
source "$(dirname "$0")/../lib/common.sh"
probe "$@"
''')
        for name in ("vlsi-smoke.sh", "pdk-smoke.sh", "asic-smoke.sh"):
            (self.repo / "tests" / name).write_text(
                'printf "smoke:%s\\n" "${0##*/}" >> "$TEST_LOG"\nexit "${TEST_SMOKE_RC:-0}"\n')

    def call(self, *args, lab=None, **env):
        return subprocess.run(["bash", str(self.script), str(lab or self.lab), *args],
                              env=self.env | env, text=True, capture_output=True)

    def prepare(self):
        result = self.call("prepare", "oss-cad")
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_read_only_commands_require_initialized_lab(self):
        for args in (("eda", "yosys", "-V"), ("verify", "oss-cad"), ("smoke", "asic"), ("counter", "gf180")):
            result = self.call(*args)
            self.assertNotEqual(result.returncode, 0)
        self.assertEqual(list(self.lab.iterdir()), [])
        self.assertFalse(self.log.exists())

    def test_invalid_actions_and_locations(self):
        for args in (("prepare", "openroad"), ("prepare", "oss-cad", "extra"),
                     ("eda", "openroad"), ("smoke", "unknown"), ("counter", "other")):
            self.assertNotEqual(self.call(*args).returncode, 0)
        self.assertNotEqual(self.call("prepare", "oss-cad", lab=self.home).returncode, 0)
        alias = self.base / "alias"
        alias.symlink_to(self.lab, target_is_directory=True)
        self.assertNotEqual(self.call("prepare", "oss-cad", lab=alias).returncode, 0)
        (self.lab / "personal").write_text("keep")
        self.assertNotEqual(self.call("prepare", "oss-cad").returncode, 0)
        self.assertEqual((self.lab / "personal").read_text(), "keep")
        self.assertFalse(self.log.exists())

    def test_environment_and_repeat(self):
        self.prepare()
        expected = ["prepare oss-cad", *[str(self.lab / name) for name in
                    ("home", "state", "config", "data", "cache", "tmp", "runtime")],
                    "unset", "unset", "unset"]
        self.assertEqual(self.log.read_text().splitlines(), expected)
        self.assertEqual((self.lab / ".guts-vlsi-lab").stat().st_mode & 0o777, 0o600)
        for name in ("home", "state", "config", "data", "cache", "tmp", "runtime"):
            self.assertEqual((self.lab / name).stat().st_mode & 0o777, 0o700)
        self.prepare()
        self.assertEqual(self.log.read_text().splitlines(), expected * 2)
        self.assertEqual(self.call("eda", "yosys", "-V").returncode, 0)
        self.assertIn("eda yosys -V", self.log.read_text())

    def test_preexisting_bad_subdir_is_rejected_before_creating_others(self):
        self.prepare()
        self.log.unlink()
        (self.lab / "tmp").rmdir()
        (self.lab / "runtime").rmdir()
        (self.lab / "runtime").symlink_to(self.home, target_is_directory=True)
        self.assertNotEqual(self.call("prepare", "oss-cad").returncode, 0)
        self.assertFalse((self.lab / "tmp").exists())
        self.assertFalse(self.log.exists())

    def test_verify_missing_artifact_and_smoke_failure(self):
        self.prepare()
        self.log.unlink()
        result = self.call("verify", "oss-cad", TEST_PRESENT="missing")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Artefacto no preparado", result.stderr)
        self.log.unlink()
        result = self.call("smoke", "asic", TEST_SMOKE_RC="7")
        self.assertEqual(result.returncode, 7, result.stderr)
        calls = [x for x in self.log.read_text().splitlines()
                 if x.startswith(("verify ", "smoke:"))]
        expected = ["verify oss-cad 1", "verify pdk-gf180 1", "verify pdk-sky130 1"]
        self.assertEqual(calls, expected + ["smoke:asic-smoke.sh"] + expected)

    def test_counter_without_verified_artifacts_has_no_run(self):
        self.prepare()
        result = self.call("counter", "gf180", TEST_PRESENT="missing")
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse((self.lab / "runs").exists())
        self.assertIn("Artefacto no preparado", result.stderr)

    def test_historical_lab_needs_prepare_for_new_private_dirs(self):
        self.prepare()
        (self.lab / "tmp").rmdir()
        (self.lab / "runtime").rmdir()
        self.assertNotEqual(self.call("verify", "oss-cad").returncode, 0)
        self.assertFalse((self.lab / "tmp").exists())
        self.prepare()
        self.assertEqual(self.call("verify", "oss-cad").returncode, 0)


if __name__ == "__main__":
    unittest.main(verbosity=2)
