#!/usr/bin/env python3
"""Respaldos C3: archivos y Git reales, HOME/XDG y gestores aislados."""

import fcntl
import os
from pathlib import Path
import shutil
import stat
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
GIT = shutil.which("git")
BASH = shutil.which("bash")
MV = shutil.which("mv")


class RecoveryTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="dotfiles-recovery-")
        self.addCleanup(self.temporary.cleanup)
        self.base = Path(self.temporary.name)
        self.repo = self.base / "repository"
        self.repo.mkdir()
        for name in ("bin", "lib", "setup", "config"):
            shutil.copytree(ROOT / name, self.repo / name)
        self.release = self.base / "os-release"
        self.release.write_text("ID=ubuntu\nVERSION_ID=24.04\nVERSION_CODENAME=noble\n")
        platform = self.repo / "lib/platform.sh"
        platform.write_text(platform.read_text().replace("/etc/os-release", str(self.release))
                            .replace("/usr/lib/os-release", str(self.base / "no-release")))
        self.home = self.base / "home with spaces"
        self.home.mkdir()
        self.config = self.base / "xdg config"
        self.config.mkdir()
        self.bin = self.base / "bin"
        self.bin.mkdir()
        self.state = self.base / "state with spaces" / "dotfiles"
        self.index = self.state / "backups"
        self.env = {k: v for k, v in os.environ.items()
                    if not k.startswith(("DOTFILES_", "GIT_", "TEST_"))}
        self.env.update(HOME=str(self.home), XDG_CONFIG_HOME=str(self.config),
                        XDG_STATE_HOME=str(self.state.parent), XDG_DATA_HOME=str(self.base / "data"),
                        XDG_CACHE_HOME=str(self.base / "cache"), XDG_CURRENT_DESKTOP="ubuntu:GNOME",
                        PATH=f"{self.bin}:{os.environ['PATH']}", GIT_CONFIG_NOSYSTEM="1",
                        DOTFILES_ALLOW_ROOT="1", DOTFILES_UPDATE="0")
        self.executable("apt-get", "exit 97\n")
        self.executable("sudo", "exit 97\n")
        self.executable("dpkg-query", "printf 'install ok installed\\n'\n")
        self.executable("gsettings", 'printf "llamada grafica\\n" > "$HOME/graphics-marker"\nexit 97\n')
        for args in (("init", "-q", "--template=", "-b", "dev"), ("add", "."), ("commit", "-qm", "fixture")):
            self.git(*args)

    def executable(self, name, body):
        path = self.bin / name
        path.write_text("#!/usr/bin/env bash\nset -eu\n" + body)
        path.chmod(0o755)

    def invoke(self, args, expected=0, **environment):
        result = subprocess.run(args, cwd=self.repo, env=self.env | environment,
                                text=True, capture_output=True, timeout=90)
        self.assertEqual(result.returncode, expected, result.stdout + result.stderr)
        return result.stdout + result.stderr

    def git(self, *args):
        return self.invoke([GIT, "-c", "core.hooksPath=/dev/null", "-c", "commit.gpgSign=false",
                            "-c", "maintenance.auto=false", "-c", "gc.auto=0",
                            "-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
                            "-C", str(self.repo), *args])

    def cli(self, *args, expected=0, **environment):
        return self.invoke([BASH, str(self.repo / "bin/dotfiles"), *args], expected, **environment)

    def git_module(self, expected=0, **environment):
        return self.invoke([BASH, str(self.repo / "setup/modules/git.sh")], expected, **environment)

    def records(self, kind=None):
        records = []
        for folder in sorted(self.index.glob("[0-9]*")):
            data = dict(line.split("=", 1) for line in (folder / "meta").read_text().splitlines())
            data.update(id=folder.name, status=(folder / "status").read_text().strip())
            if kind is None or data["kind"] == kind:
                records.append(data)
        return records

    def record(self, object_name, kind="link"):
        return [r for r in self.records(kind) if r["object"] == object_name][-1]

    def snapshot(self):
        result = {}
        # No seguir enlaces; incluir indice y referencias Git.
        for path in self.base.rglob("*"):
            info = path.lstat()
            data = os.readlink(path) if path.is_symlink() else path.read_bytes() if stat.S_ISREG(info.st_mode) else None
            result[str(path.relative_to(self.base))] = (info.st_mode, info.st_mtime_ns, data)
        return result

    def readonly(self, *args, expected=0, **environment):
        before = self.snapshot()
        output = self.cli(*args, expected=expected, **environment)
        self.assertEqual(self.snapshot(), before)
        return output

    def test_index_restore_files_directories_and_symlinks(self):
        zsh = self.home / ".zshrc"
        zsh.write_text("configuracion anterior\n")
        directory = self.config / "nvim"
        directory.mkdir()
        (directory / "init.lua").write_text("personal\n")
        outside = self.base / "unmanaged"
        outside.write_text("no tocar\n")
        (directory / "external").symlink_to(outside)
        kitty = self.config / "kitty"
        kitty.symlink_to(self.base / "missing")
        command = self.home / ".local/bin/dotfiles"
        command.parent.mkdir(parents=True)
        command.symlink_to(outside)
        settings = self.config / "Code/User/settings.json"
        settings.parent.mkdir(parents=True)
        settings.write_text('{"editor.tabSize": 8}\n')
        self.cli("link")
        self.assertEqual(len(self.records("link")), 7)
        self.assertEqual(self.index.stat().st_mode & 0o777, 0o700)
        for row in self.records("link"):
            self.assertEqual(row["status"], "applied")
            folder = self.index / row["id"]
            self.assertEqual(folder.stat().st_mode & 0o777, 0o700)
            self.assertEqual((folder / "meta").stat().st_mode & 0o777, 0o600)
            self.assertEqual(Path(row["backup"]).parent.stat().st_mode & 0o777, 0o700)
        self.readonly("link")
        self.assertIn("respaldo", self.readonly("backups", self.record("zshrc")["id"]).lower())
        for object_name in ("zshrc", "nvim", "kitty", "dotfiles", "ruff", "btop-theme", "vscode-settings"):
            row = self.record(object_name)
            self.readonly("restore", row["id"], "--dry-run")
            self.cli("restore", row["id"])
            self.assertEqual(self.record(object_name)["status"], "restored")
            self.assertTrue((Path(row["backup"]).parent / "replaced").is_symlink())
        self.assertEqual(settings.read_text(), '{"editor.tabSize": 8}\n')
        self.assertEqual(zsh.read_text(), "configuracion anterior\n")
        self.assertEqual((directory / "init.lua").read_text(), "personal\n")
        self.assertTrue((directory / "external").is_symlink())
        self.assertEqual(os.readlink(kitty), str(self.base / "missing"))
        self.assertEqual(os.readlink(command), str(outside))
        self.assertFalse((self.config / "ruff/ruff.toml").exists())
        self.assertEqual(outside.read_text(), "no tocar\n")
        self.assertFalse((self.home / "graphics-marker").exists())
        self.assertFalse((self.state / "install.state").exists())

    def test_retire_legacy_links_preserves_original_and_foreign_files(self):
        personal = self.config / "tmux/tmux.conf"
        personal.parent.mkdir()
        personal.write_text("configuración personal\n")
        foreign = self.config / "fastfetch/config.jsonc"
        foreign.parent.mkdir()
        foreign.write_text("configuración ajena\n")
        source = self.repo / "config/tmux/tmux.conf"
        source.parent.mkdir(exist_ok=True)
        source.write_text("configuración histórica\n")
        self.invoke([BASH, "-c", '''
source "$1/lib/common.sh"
source "$1/lib/state.sh"
source "$1/lib/links.sh"
dotfiles_state_lock paths
dotfiles_link_publish tmux "$2" "$3" file
dotfiles_link_publish artifact-fastfetch-bin "$HOME/.local/opt/dotfiles-artifacts/fastfetch/active/payload/usr/bin/fastfetch" "$HOME/.local/bin/fastfetch" artifact
''', "bash", str(self.repo), str(source), str(personal)])
        source.unlink()
        bin_link = self.home / ".local/bin/fastfetch"
        self.assertTrue(personal.is_symlink() and bin_link.is_symlink())
        backup = self.record("tmux")["backup"]
        self.readonly("restore", self.record("tmux")["id"], "--dry-run")
        self.cli("link")
        self.assertEqual(personal.read_text(), "configuración personal\n")
        self.assertFalse(personal.is_symlink())
        self.assertFalse(bin_link.is_symlink())
        self.assertEqual(foreign.read_text(), "configuración ajena\n")
        self.assertEqual(self.record("tmux")["status"], "restored")
        self.assertTrue((Path(backup).parent / "replaced").is_symlink())
        self.assertEqual(self.record("artifact-fastfetch-bin")["status"], "restored")
        before = self.snapshot()
        self.cli("link")
        self.assertEqual(self.snapshot(), before)

    def test_modified_destination_and_backup_are_not_overwritten(self):
        zsh = self.home / ".zshrc"
        zsh.write_text("anterior\n")
        self.cli("link")
        row = self.record("zshrc")
        zsh.unlink()
        zsh.write_text("edicion posterior\n")
        self.assertIn("Destino modificado", self.readonly("link", expected=1))
        self.assertIn("Conflicto de restauracion", self.readonly("restore", row["id"], "--dry-run", expected=1))
        self.assertIn("Conflicto de restauracion", self.readonly("restore", row["id"], expected=1))
        self.assertEqual(zsh.read_text(), "edicion posterior\n")
        # Un respaldo alterado tambien se rechaza, aunque el enlace siga sano.
        nvim = self.record("nvim")
        Path(nvim["backup"]).write_text("respaldo falso\n")
        self.assertIn("Respaldo alterado", self.readonly("restore", nvim["id"], "--dry-run", expected=1))

    def test_protected_parents_and_legacy_compatible_links(self):
        outside = self.base / "outside"
        outside.mkdir()
        (outside / "ruff.toml").write_text("ajeno\n")
        (self.config / "ruff").symlink_to(outside)
        self.assertIn("Padre simbolico inesperado", self.readonly("link", expected=1))
        (self.config / "ruff").unlink()
        (self.home / ".zshrc").symlink_to(self.repo / "config/zsh/.zshrc")
        legacy = self.home / ".zshrc.backup.legacy"
        legacy.mkdir(mode=0o700)
        (legacy / "original").write_text("respaldo anterior a C3\n")
        self.assertIn("compatible-sin-indice", self.cli("link"))
        self.assertNotIn("zshrc", {r["object"] for r in self.records("link")})
        self.assertIn("Respaldo hermano sin indice", self.readonly("backups"))
        self.assertEqual((legacy / "original").read_text(), "respaldo anterior a C3\n")
        self.assertEqual((outside / "ruff.toml").read_text(), "ajeno\n")

    def test_readonly_reports_invalid_paths_and_unknown_restore(self):
        # Las consultas condicionales de plan tambien deben propagar los
        # errores de canonicalizacion; no basta con imprimirlos en stderr.
        outside = self.base / "outside"
        outside.mkdir()
        (self.config / "ruff").symlink_to(outside)
        output = self.readonly("plan", expected=1)
        self.assertIn("[BLOQUEO] [error] Padre simbolico inesperado:", output)
        (self.config / "ruff").unlink()
        output = self.readonly("plan", expected=1, GIT_CONFIG_GLOBAL=str(outside / "config"))
        self.assertIn("Destino fuera de HOME/XDG_CONFIG_HOME", output)
        self.assertIn("[BLOQUEO] Configuracion global Git incompatible", output)
        self.assertIn("Registro de respaldo invalido", self.readonly("restore", "000000000001", expected=1))
        self.assertFalse(self.state.exists())

    def test_managed_link_change_and_reverse_chain(self):
        zsh = self.home / ".zshrc"
        zsh.write_text("anterior\n")
        self.cli("link")
        first = self.record("zshrc")
        alternative = self.repo / "config/zsh/new.zsh"
        alternative.write_text("# fixture\n")
        manifest = self.repo / "setup/manifest.sh"
        manifest.write_text(manifest.read_text().replace("config/zsh/.zshrc", "config/zsh/new.zsh"))
        self.assertIn("Destino actualizar", self.cli("link"))
        latest = self.record("zshrc")
        self.assertNotEqual(first["id"], latest["id"])
        self.assertEqual(zsh.resolve(), alternative)
        self.assertIn("ultimo registro activo", self.readonly("restore", first["id"], "--dry-run", expected=1))
        self.cli("restore", latest["id"])
        self.cli("restore", first["id"])
        self.assertEqual(zsh.read_text(), "anterior\n")

    def test_failed_index_publication_preserves_original(self):
        zsh = self.home / ".zshrc"
        zsh.write_text("anterior\n")
        self.executable("mv", f'''if [[ "${{@: -2:1}}" == */backups/.new.* ]]; then exit 97; fi
exec "{MV}" "$@"
''')
        self.assertIn("No se pudo publicar el respaldo", self.cli("link", expected=1))
        self.assertEqual(zsh.read_text(), "anterior\n")
        self.assertEqual(self.records(), [])

    def test_failed_replacement_rolls_back_only_own_move(self):
        zsh = self.home / ".zshrc"
        zsh.write_text("anterior\n")
        self.executable("mv", f'''if [[ "${{@: -2:1}}" == */.zshrc.backup.*/next ]]; then exit 97; fi
exec "{MV}" "$@"
''')
        self.assertIn("No se pudo crear el enlace", self.cli("link", expected=1))
        self.assertEqual(zsh.read_text(), "anterior\n")
        self.assertEqual(self.record("zshrc")["status"], "restored")

    def test_failed_original_move_can_close_pending_record(self):
        zsh = self.home / ".zshrc"
        zsh.write_text("anterior\n")
        self.executable("mv", f'''if [[ "${{@: -1}}" == */.zshrc.backup.*/original ]]; then exit 97; fi
exec "{MV}" "$@"
''')
        self.assertIn("No se pudo respaldar", self.cli("link", expected=1))
        self.assertEqual(zsh.read_text(), "anterior\n")
        row = self.record("zshrc")
        self.assertEqual(row["status"], "prepared")
        self.readonly("restore", row["id"], "--dry-run")
        (self.bin / "mv").unlink()
        self.cli("restore", row["id"])
        self.assertEqual(self.record("zshrc")["status"], "restored")

    def test_interruption_after_original_move_and_explicit_recovery(self):
        zsh = self.home / ".zshrc"
        zsh.write_text("anterior\n")
        self.executable("mv", f'''if [[ "${{@: -2:1}}" == "$HOME/.zshrc" && "${{@: -1}}" == */original ]]; then
    "{MV}" "$@"
    kill -KILL "$PPID"
    exit 97
fi
exec "{MV}" "$@"
''')
        self.cli("link", expected=-9)
        row = self.record("zshrc")
        self.assertEqual(row["status"], "prepared")
        self.assertFalse(zsh.exists())
        self.assertEqual(Path(row["backup"]).read_text(), "anterior\n")
        self.assertIn("Recuperacion pendiente", self.readonly("link", expected=1))
        self.assertIn("Recuperacion pendiente", self.readonly("plan", expected=1))
        self.readonly("restore", row["id"], "--dry-run")
        (self.bin / "mv").unlink()
        self.cli("restore", row["id"])
        self.assertEqual(zsh.read_text(), "anterior\n")
        self.cli("link")
        self.assertEqual(self.record("zshrc")["status"], "applied")

    def test_concurrent_lock_allows_inspection_not_write(self):
        zsh = self.home / ".zshrc"
        zsh.write_text("anterior\n")
        self.cli("link")
        row = self.record("zshrc")
        with (self.state / "install.lock").open("rb+") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            self.readonly("backups")
            self.readonly("restore", row["id"], "--dry-run")
            self.assertIn("Otra instalación", self.readonly("restore", row["id"], expected=1))
            self.assertIn("Otra instalación", self.readonly("link", expected=1))
        self.cli("restore", row["id"])
        self.assertEqual(zsh.read_text(), "anterior\n")

    def test_protected_state_and_damaged_index_are_rejected(self):
        zsh = self.home / ".zshrc"
        zsh.write_text("anterior\n")
        self.assertIn("Destino protegido", self.readonly(
            "link", expected=1, XDG_STATE_HOME=str(self.config / "nvim")
        ))
        self.cli("link")
        row = self.record("zshrc")
        index_record = self.index / row["id"] / "status"
        index_record.write_bytes(b"applied\0\n")
        self.assertIn("byte NUL", self.readonly("restore", row["id"], "--dry-run", expected=1))
        self.assertIn("byte NUL", self.readonly("link", expected=1))

    def config_value(self, path, *args, expected=0):
        return self.invoke([GIT, "config", "--file", str(path), "--no-includes", *args], expected)

    def test_git_selective_values_and_identity_preserved(self):
        config = self.home / ".gitconfig"
        for key, value in (("user.name", "Fixture"), ("user.email", "fixture@example.invalid"),
                           ("credential.helper", "fixture-only"), ("http.extraHeader", "fixture-only"),
                           ("push.autoSetupRemote", "false"), ("push.autoSetupRemote", "true"),
                           ("color.ui", "auto"), ("branch.sort", "a\nb"),
                           ("column.ui", "")):
            self.config_value(config, "--add", key, value)
        original = {k: self.config_value(config, "--get-all", k) for k in
                    ("user.name", "user.email", "credential.helper", "http.extraHeader", "push.autoSetupRemote", "branch.sort", "column.ui")}
        self.git_module()
        self.assertEqual(len(self.records("git")), 7)
        self.assertNotIn("color.ui", {r["object"] for r in self.records("git")})
        before = self.snapshot()
        self.git_module()
        self.assertEqual(self.snapshot(), before)
        for name in ("push.autoSetupRemote", "branch.sort", "column.ui", "fetch.prune"):
            row = self.record(name, "git")
            self.readonly("restore", row["id"], "--dry-run")
            self.cli("restore", row["id"])
        self.config_value(config, "--get", "fetch.prune", expected=1)
        for key, value in original.items():
            self.assertEqual(self.config_value(config, "--get-all", key), value)
        self.assertEqual((self.index / self.record("push.autoSetupRemote", "git")["id"] / "values").read_bytes(),
                         b"false\0true\0")
        for f in self.index.rglob("values"):
            self.assertNotIn(b"fixture-only", f.read_bytes())

    def test_git_query_preserves_status_and_nul_records(self):
        # Se prueba el mismo transporte usado por plan, doctor y restore;
        # no se confunden un valor vacío, clave ausente y error de Git.
        code = r"""
source lib/common.sh
source lib/state.sh
source lib/git-config.sh
dotfiles_git_read() {
    case "$2" in
        values) printf 'one\0\0line\nbreak\0'; return 0 ;;
        absent) return 1 ;;
        invalid) return 4 ;;
        truncated) printf 'incomplete'; return 1 ;;
    esac
}
for ((i=0; i<40; i++)); do
    dotfiles_git_config_query values
    [[ ${#DOTFILES_GIT_VALUES[@]} == 3 && "${DOTFILES_GIT_VALUES[0]}" == one &&
       -z "${DOTFILES_GIT_VALUES[1]}" && "${DOTFILES_GIT_VALUES[2]}" == $'line\nbreak' ]]
    if dotfiles_git_config_query absent; then exit 97; else [[ $? == 1 ]]; fi
    [[ ${#DOTFILES_GIT_VALUES[@]} == 0 ]]
    if dotfiles_git_config_query invalid; then exit 97; else [[ $? == 4 ]]; fi
    if dotfiles_git_config_query truncated; then exit 97; else [[ $? == 2 ]]; fi
    [[ ${#DOTFILES_GIT_VALUES[@]} == 0 ]]
done
"""
        self.invoke([BASH, "-c", code])

    def test_git_scope_xdg_override_and_includes(self):
        xdg = self.config / "git/config"
        xdg.parent.mkdir()
        self.config_value(xdg, "--add", "fetch.prune", "false")
        self.git_module()
        self.assertFalse((self.home / ".gitconfig").exists())
        row = self.record("fetch.prune", "git")
        self.assertEqual(row["destination"], str(xdg))
        self.cli("restore", row["id"])
        self.assertEqual(self.config_value(xdg, "--get", "fetch.prune").strip(), "false")
        explicit = self.home / "alternate git"
        self.config_value(explicit, "--add", "user.name", "Alternate")
        self.git_module(GIT_CONFIG_GLOBAL=str(explicit))
        self.assertEqual(self.record("fetch.prune", "git")["destination"], str(explicit))
        included = self.home / "included"
        self.config_value(included, "--add", "fetch.prune", "false")
        self.config_value(explicit, "--add", "include.path", str(included))
        before = self.snapshot()
        self.assertIn("otro archivo global o incluido", self.git_module(expected=1, GIT_CONFIG_GLOBAL=str(explicit)))
        self.assertEqual(self.snapshot(), before)

    def test_git_drift_and_interrupted_multi_value_restore(self):
        config = self.home / ".gitconfig"
        self.config_value(config, "--add", "push.autoSetupRemote", "false")
        self.config_value(config, "--add", "push.autoSetupRemote", "true")
        self.git_module()
        row = self.record("push.autoSetupRemote", "git")
        self.config_value(config, "--replace-all", "push.autoSetupRemote", "false")
        self.assertIn("Conflicto de restauracion Git", self.readonly("restore", row["id"], "--dry-run", expected=1))
        before = self.snapshot()
        self.assertIn("Clave Git modificada", self.git_module(expected=1))
        self.assertEqual(self.snapshot(), before)
        self.config_value(config, "--replace-all", "push.autoSetupRemote", "true")
        self.executable("git", f'''for arg in "$@"; do
    if [[ "$arg" == --add ]]; then exit 97; fi
done
exec "{GIT}" "$@"
''')
        self.assertIn("recuperacion pendiente", self.cli("restore", row["id"], expected=1))
        self.assertEqual(self.record("push.autoSetupRemote", "git")["status"], "restoring")
        (self.bin / "git").unlink()
        self.readonly("restore", row["id"], "--dry-run")
        self.cli("restore", row["id"])
        self.assertEqual(self.config_value(config, "--get-all", "push.autoSetupRemote"), "false\ntrue\n")

    def test_git_duplicate_global_scope_and_implicit_value_refused(self):
        home = self.home / ".gitconfig"
        xdg = self.config / "git/config"
        xdg.parent.mkdir()
        self.config_value(home, "--add", "fetch.prune", "false")
        self.config_value(xdg, "--add", "fetch.prune", "true")
        before = self.snapshot()
        self.assertIn("otro archivo global o incluido", self.git_module(expected=1))
        self.assertEqual(self.snapshot(), before)
        self.config_value(xdg, "--unset-all", "fetch.prune")
        home.write_text("[push]\n\tautoSetupRemote\n")
        before = self.snapshot()
        self.assertIn("Valor implicito Git", self.git_module(expected=1))
        self.assertEqual(self.snapshot(), before)


if __name__ == "__main__":
    unittest.main(verbosity=2)
