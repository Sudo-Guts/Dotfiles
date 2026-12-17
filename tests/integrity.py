#!/usr/bin/env python3
"""A5.6: dispositivo simulado, huellas reales, sin red ni paquetes."""
import hashlib
import os
from pathlib import Path
import stat
import subprocess
import unittest

import recovery
import artifacts


class IntegrityTests(unittest.TestCase):
    def fixture(self, cls):
        fixture = cls()
        fixture.setUp()
        self.addCleanup(fixture.doCleanups)
        return fixture

    def device(self, f, value):
        # Sustituir solo el valor %d; inode, metadatos y tar son reales.
        f.executable("stat", f'''
if [[ "$1" == -c && "$2" == '%d:%i:%f:%u:%g:%y' ]]; then
  output=$(/usr/bin/stat "$@")
  printf '%s:%s\\n' {value} "${{output#*:}}"
elif [[ "$1" == -c && "$2" == '%d' ]]; then printf '%s\\n' {value}
else exec /usr/bin/stat "$@"; fi
''')

    def legacy(self, f):
        path = f.repo / "lib/backups.sh"
        self.original = path.read_text()
        # Solo para generar registros fixture con formato v1.
        with path.open("a") as stream:
            stream.write('''
dotfiles_object_fingerprint() {
    local row v2 v1 ignored
    row="$(dotfiles_object_fingerprints "$1")" || return 1
    read -r v2 v1 ignored <<< "$row"
    printf '%s\\n' "$v1"
}
''')
        self.device(f, 43)

    def upgrade(self, f):
        (f.repo / "lib/backups.sh").write_text(self.original)
        self.device(f, 42)

    def snapshot(self, f):
        return {str(p): (p.lstat().st_ino, p.lstat().st_mode, p.lstat().st_mtime_ns,
                         os.readlink(p) if p.is_symlink() else p.read_bytes() if stat.S_ISREG(p.lstat().st_mode) else None)
                for p in f.base.rglob("*")}

    def test_v1_exact_and_v2_device_independent(self):
        f = self.fixture(recovery.RecoveryTests)
        p = f.home / "object"
        p.symlink_to("target\n")
        code = 'source "$1/lib/common.sh"; source "$1/lib/backups.sh"; dotfiles_object_fingerprints "$2" 43'
        self.device(f, 43)
        old = f.invoke(["bash", "-c", code, "bash", str(f.repo), str(p)]).split()
        env = dict(os.environ, LC_ALL="C", TZ="UTC")
        metadata = subprocess.check_output(["/usr/bin/stat", "-c", "%d:%i:%f:%u:%g:%y", "--", str(p)], env=env).rstrip(b"\n")
        legacy = hashlib.sha256(b"43:" + metadata.split(b":", 1)[1] + b"\0target\n\0").hexdigest()
        self.assertEqual(old[1:], [legacy, legacy])
        self.device(f, 42)
        changed = f.invoke(["bash", "-c", code, "bash", str(f.repo), str(p)]).split()
        self.assertEqual(old[0], changed[0])
        self.assertNotEqual(old[1], changed[1])
        self.assertEqual(changed[2], legacy)
        directory = f.home / "tree"
        directory.mkdir()
        (directory / "content").write_text("real")
        (directory / "relative").symlink_to("content")
        metadata = subprocess.check_output(["/usr/bin/stat", "-c", "%d:%i:%f:%u:%g:%y", "--", str(directory)], env=env).rstrip(b"\n")
        archive = subprocess.check_output(["tar", "--sort=name", "--format=gnu", "--numeric-owner",
            "--transform=flags=rh;s|^[^/]*|object|", "-cf", "-", "-C", str(directory.parent), "--", directory.name], env=env)
        expected = hashlib.sha256(b"43:" + metadata.split(b":", 1)[1] + b"\n" + hashlib.sha256(archive).hexdigest().encode() + b"\n").hexdigest()
        new = f.invoke(["bash", "-c", code, "bash", str(f.repo), str(directory)]).split()
        self.assertEqual(new[2], expected)

    def test_migrate_restore_and_idempotence(self):
        f = self.fixture(recovery.RecoveryTests)
        self.legacy(f)
        zsh = f.home / ".zshrc"
        zsh.write_text("original")
        nvim = f.config / "nvim"
        nvim.mkdir()
        (nvim / "init.lua").write_text("personal")
        f.cli("link")
        row = f.record("zshrc")
        f.git_module()
        self.upgrade(f)
        self.assertIn("Respaldo alterado", f.cli("restore", row["id"], "--dry-run", expected=1))
        before = self.snapshot(f)
        self.assertIn("Huella original no coincide", f.cli("integrity-migrate", "--legacy-device", "44", "--dry-run", expected=1))
        self.assertEqual(self.snapshot(f), before)
        self.assertIn(f"Metadatos a convertir: {len(f.records('link'))}", f.cli("integrity-migrate", "--legacy-device", "43", "--dry-run"))
        self.assertEqual(self.snapshot(f), before)
        f.cli("integrity-migrate", "--legacy-device", "43")
        self.assertTrue(all(r["after"].startswith("v2:") for r in f.records("link")))
        self.assertTrue(all(not r["after"].startswith("v2:") for r in f.records("git")))
        self.assertEqual(zsh.lstat().st_ino, before[str(zsh)][0])
        self.assertTrue(list(f.state.glob("integrity-v2.*")))
        after = self.snapshot(f)
        self.assertIn("Metadatos a convertir: 0", f.cli("integrity-migrate", "--legacy-device", "43"))
        self.assertEqual(self.snapshot(f), after)
        self.device(f, 41)
        f.cli("restore", row["id"], "--dry-run")
        f.cli("restore", row["id"])
        self.assertEqual(zsh.read_text(), "original")

    def test_backup_drift_blocks_entire_migration(self):
        f = self.fixture(recovery.RecoveryTests)
        self.legacy(f)
        p = f.home / ".zshrc"
        p.write_text("original")
        f.cli("link")
        row = f.record("zshrc")
        self.upgrade(f)
        saved = Path(row["backup"])
        st = saved.stat()
        saved.write_text("alterado")
        os.utime(saved, ns=(st.st_atime_ns, st.st_mtime_ns))
        before = self.snapshot(f)
        self.assertIn("Huella original no coincide", f.cli("integrity-migrate", "--legacy-device", "43", expected=1))
        self.assertEqual(self.snapshot(f), before)

    def test_receipt_and_activators_migrate_without_download(self):
        f = self.fixture(artifacts.ActivationTests)
        self.legacy(f)
        f.fixture("1.0.0")
        f.run_install()
        old_container = f.active.resolve()
        f.fixture("2.0.0")
        f.run_install()
        new_container = f.active.resolve()
        self.upgrade(f)
        # Probar que un payload alterado, incluso con mtime conservado,
        # impide convertir cualquier registro.
        p = new_container / "payload/serie"
        st = p.stat()
        p.write_text("2.0.X")
        os.utime(p, ns=(st.st_atime_ns, st.st_mtime_ns))
        before = self.snapshot(f)
        self.assertIn("Huella original no coincide", f.cli("integrity-migrate", "--legacy-device", "43", ok=(1,)))
        self.assertEqual(self.snapshot(f), before)
        p.write_text("2.0.0")
        os.utime(p, ns=(st.st_atime_ns, st.st_mtime_ns))
        before = self.snapshot(f)
        f.cli("integrity-migrate", "--legacy-device", "43", "--dry-run")
        self.assertEqual(self.snapshot(f), before)
        f.cli("integrity-migrate", "--legacy-device", "43")
        for container in (old_container, new_container):
            self.assertIn("|v2:", (container / "receipt").read_text())
        self.assertEqual(f.active.resolve(), new_container)
        self.device(f, 40)
        f.run_install(TEST_FAIL_DOWNLOAD="1")
        f.cli("restore", f.records()[-1].name, "--dry-run")
        f.cli("restore", f.records()[-1].name)
        self.assertEqual(f.active.resolve(), old_container)

    def test_v2_rejects_recreated_link_and_content_change(self):
        f = self.fixture(recovery.RecoveryTests)
        p = f.home / ".zshrc"
        p.write_text("personal")
        self.device(f, 43)
        f.cli("link")
        row = f.record("zshrc")
        self.device(f, 42)
        f.readonly("link")
        target = os.readlink(p)
        # Create the replacement before removing the original inode.
        replacement = f.home / "replacement"
        replacement.symlink_to(target)
        os.replace(replacement, p)
        self.assertIn("Destino modificado", f.readonly("link", expected=1))
        self.assertIn("Conflicto", f.readonly("restore", row["id"], "--dry-run", expected=1))

    def test_interrupted_metadata_publication_can_resume(self):
        f = self.fixture(recovery.RecoveryTests)
        self.legacy(f)
        f.cli("link")
        self.upgrade(f)
        f.executable("mv", f'''if [[ "${{@: -1}}" == */000000000002/meta ]]; then exit 97; fi
exec "{recovery.MV}" "$@"
''')
        self.assertIn("Migracion interrumpida", f.cli("integrity-migrate", "--legacy-device", "43", expected=1))
        rows = f.records("link")
        self.assertTrue(rows[0]["after"].startswith("v2:"))
        self.assertFalse(rows[1]["after"].startswith("v2:"))
        journal = next(f.state.glob("integrity-v2.*"))
        self.assertEqual(len(list(journal.glob("*.original"))), len(rows))
        (f.bin / "mv").unlink()
        f.cli("integrity-migrate", "--legacy-device", "43")
        self.assertTrue(all(r["after"].startswith("v2:") for r in f.records("link")))
        f.readonly("integrity-migrate", "--legacy-device", "43")

    def test_restored_history_migrates_and_preserves_reverse_chain(self):
        f = self.fixture(recovery.RecoveryTests)
        self.legacy(f)
        p = f.home / ".zshrc"
        p.write_text("personal")
        f.cli("link")
        first = f.record("zshrc")
        new = f.repo / "config/zsh/new.zsh"
        new.write_text("# fixture")
        manifest = f.repo / "setup/manifest.sh"
        original_manifest = manifest.read_text()
        manifest.write_text(original_manifest.replace("config/zsh/.zshrc", "config/zsh/new.zsh"))
        f.cli("link")
        latest = f.record("zshrc")
        f.cli("restore", latest["id"])
        manifest.write_text(original_manifest)
        self.upgrade(f)
        f.cli("integrity-migrate", "--legacy-device", "43")
        self.assertEqual(f.record("zshrc")["status"], "restored")
        f.cli("restore", first["id"])
        self.assertEqual(p.read_text(), "personal")

    def test_mark_applied_requires_doctor_and_preserves_options(self):
        f = self.fixture(recovery.RecoveryTests)
        f.cli("link")
        # Only fixture doctor is simulated; genuine state and Git guard.
        (f.repo / "bin/doctor.sh").write_text(
            '#!/bin/bash\n[[ "$DOTFILES_DOCTOR_ALLOW_PENDING" == 1 ]] || exit 98\nexit "${TEST_DOCTOR_RC:-0}"\n')
        f.git("add", "bin/doctor.sh")
        f.git("commit", "-qm", "base fixture")
        base = f.git("rev-parse", "HEAD").strip()
        state = f.state / "install.state"
        state.write_text(f"schema=4\napplied_commit={base}\npending_commit=\nriscv=1\ndocker=0\ngnome=1\napache=0\nssh=1\navr=0\nstm32=1\n")
        path = f.repo / "lib/integrity.sh"
        path.write_text(path.read_text().replace("5e2a337938e78dce1ab8be2c35f47fa346f3925a", base))
        f.git("add", "lib/integrity.sh")
        f.git("commit", "-qm", "hotfix fixture")
        head = f.git("rev-parse", "HEAD").strip()
        before = state.read_text()
        f.readonly("integrity-migrate", "--legacy-device", "43", "--mark-applied", "--dry-run")
        self.assertIn("no se marca revision aplicada", f.cli("integrity-migrate", "--legacy-device", "43", "--mark-applied", expected=1, TEST_DOCTOR_RC="1"))
        self.assertEqual(state.read_text(), before)
        f.cli("integrity-migrate", "--legacy-device", "43", "--mark-applied")
        self.assertEqual(state.read_text(), before.replace(base, head))
        self.assertTrue(list(f.state.glob("install.state.integrity.*")))
        f.readonly("integrity-migrate", "--legacy-device", "43", "--mark-applied")

    def test_metadata_type_mismatch_is_not_repaired(self):
        f = self.fixture(recovery.RecoveryTests)
        p = f.home / ".zshrc"
        p.write_text("original")
        f.cli("link")
        row = f.record("zshrc")
        meta = f.index / row["id"] / "meta"
        meta.write_text(meta.read_text().replace("type=file", "type=directory"))
        f.readonly("integrity-migrate", "--legacy-device", "43", "--dry-run", expected=1)

    def test_pending_index_refused_without_metadata_changes(self):
        f = self.fixture(recovery.RecoveryTests)
        self.legacy(f)
        f.cli("link")
        row = f.record("zshrc")
        (f.index / row["id"] / "status").write_text("prepared\n")
        self.upgrade(f)
        before = self.snapshot(f)
        self.assertIn("Recuperacion pendiente", f.cli("integrity-migrate", "--legacy-device", "43", expected=1))
        self.assertEqual(self.snapshot(f), before)


if __name__ == "__main__":
    unittest.main(verbosity=2)
