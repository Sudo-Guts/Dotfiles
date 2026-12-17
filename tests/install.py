#!/usr/bin/env python3
"""Regresiones del instalador con Git local y sustitutos sin red ni privilegios."""

import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
GIT = shutil.which("git")


class InstallationTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory(prefix="dotfiles-install-test-")
        self.addCleanup(self.directory.cleanup)
        self.base = Path(self.directory.name)
        self.bin = self.base / "bin"
        self.bin.mkdir()
        self.env = dict(os.environ)
        for key in ("DOTFILES_APT_STAMP", "DOTFILES_APT_PACKAGES", "DOTFILES_NVIM_MODULES", "DOTFILES_UPDATE_REPO", "DOTFILES_UPDATE_APPLY_COMMIT"):
            self.env.pop(key, None)
        self.env.update(HOME=str(self.base / "home with spaces"), XDG_CONFIG_HOME=str(self.base / "config"), XDG_STATE_HOME=str(self.base / "state"), XDG_DATA_HOME=str(self.base / "data"), XDG_CACHE_HOME=str(self.base / "cache"), XDG_CURRENT_DESKTOP="XFCE", DOTFILES_ALLOW_ROOT="1", DOTFILES_UPDATE="0", PATH=f"{self.bin}:{os.environ['PATH']}")
        # Preflight exige el HOME real de un usuario antes de instalar.
        Path(self.env["HOME"]).mkdir()
        self.module_log = self.base / "modules.log"
        self.env["TEST_MODULE_LOG"] = str(self.module_log)
        self.release = self.base / "os-release"
        self.release.write_text('ID=ubuntu\nNAME="Ubuntu"\nVERSION_ID="24.04"\nVERSION_CODENAME=noble\n')
        self.executable("apt-get", "exit 97\n")
        self.executable("dpkg-query", "exit 97\n")
        self.executable("sudo", "exit 97\n")
        self.graphics_log = self.base / "graphics.log"
        self.env["TEST_GRAPHICS_LOG"] = str(self.graphics_log)
        self.executable("gsettings", 'printf "%s\\n" "$*" >> "$TEST_GRAPHICS_LOG"\nexit 97\n')

    def invoke(self, command, check=True, **environment):
        result = subprocess.run(command, cwd=ROOT, env=self.env | environment, text=True, capture_output=True)
        if check:
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        return result

    def shell(self, code, repo=ROOT, **environment):
        return self.invoke(["bash", "-c", code, "bash", str(repo)], **environment)

    def executable(self, name, content):
        path = self.bin / name
        path.write_text("#!/usr/bin/env bash\nset -eu\n" + content)
        path.chmod(0o755)

    def git(self, repo, *arguments):
        return self.invoke([GIT, "-c", "core.hooksPath=/dev/null", "-c", "commit.gpgSign=false", "-c", "user.name=Test", "-c", "user.email=test@example.invalid", "-C", str(repo), *arguments])

    def repository(self, stubs=True, stub_doctor=True):
        repo = self.base / "repository"
        repo.mkdir()
        for name in ("bin", "lib", "setup", "config"):
            shutil.copytree(ROOT / name, repo / name)
        platform = repo / "lib/platform.sh"
        platform.write_text(platform.read_text().replace("/etc/os-release", str(self.release)).replace("/usr/lib/os-release", str(self.base / "no-os-release")))
        if stubs:
            # Se simulan solo instaladores, no la decision de los gates fisicos.
            for module in (repo / "setup/modules").glob("*.sh"):
                module.write_text('#!/usr/bin/env bash\nset -eu\nname="${0##*/}"\nprintf "%s\\n" "${name%.sh}" >> "$TEST_MODULE_LOG"\n[[ "${TEST_FAIL_MODULE:-}" != "${name%.sh}" ]]\n')
            if stub_doctor:
                (repo / "bin/doctor.sh").write_text("#!/usr/bin/env bash\nexit 0\n")
        self.git(repo, "init", "--quiet", "--template=", "-b", "main")
        self.git(repo, "add", ".")
        self.git(repo, "commit", "--quiet", "-m", "fixture")
        return repo

    def test_debian_keeps_core_installation(self):
        self.release.write_text('ID=debian\nNAME="Debian GNU/Linux"\nVERSION_ID="12"\n')
        repo = self.repository()
        result, modules = self.install(repo, "--with-avr")
        self.assertIn("ID=debian", result.stdout)
        self.assertTrue({"cpp", "python", "hdl", "avr"}.issubset(modules))
        self.assertEqual(self.state()["schema"], "4")

    def install(self, repo, *options, **environment):
        self.module_log.unlink(missing_ok=True)
        result = self.invoke(["bash", str(repo / "bin/dotfiles"), "install", *options], **environment)
        return result, self.module_log.read_text().splitlines()

    def state(self):
        path = Path(self.env["XDG_STATE_HOME"]) / "dotfiles/install.state"
        return dict(line.split("=", 1) for line in path.read_text().splitlines())

    def test_core_and_persistent_options(self):
        repo = self.repository()
        # Un ORFS experimental previo no debe ser tocado ni requerido.
        orfs = Path(self.env["HOME"]) / ".local/opt/dotfiles-artifacts/orfs"
        orfs.mkdir(parents=True)
        existing = orfs / "previous"
        existing.mkdir()
        (existing / "keep").write_text("preserve")
        (orfs / "active").symlink_to(existing)
        result, modules = self.install(repo)
        self.assertTrue({"cpp", "python", "hdl", "tmux", "btop", "fastfetch", "vscode", "zen",
                         "typst", "tinymist", "websocat", "oss-cad", "pdk-gf180", "pdk-sky130", "klayout-python", "physical-verification"}.issubset(modules))
        self.assertFalse({"openroad", "vlsi-signoff", "orfs"}.intersection(modules))
        for text in ("[DIFERIDO] openroad:", "[PENDIENTE DE VALIDACION] vlsi-signoff:", "[EXPERIMENTAL] orfs:"):
            self.assertIn(text, result.stdout)
        self.assertFalse({"avr", "riscv", "docker", "apache", "ssh", "gnome"}.intersection(modules))
        self.assertEqual(modules[-1], "nvim-tools")
        for tool in ("typst", "tinymist", "websocat"):
            self.assertLess(modules.index(tool), modules.index("nvim-tools"))
        self.assertEqual(len(modules), len(set(modules)))
        _, modules = self.install(repo, "--with-avr", "--with-ssh", "--with-gnome")
        self.assertTrue({"avr", "ssh"}.issubset(modules))
        self.assertNotIn("gnome", modules)
        _, repeated = self.install(repo)
        self.assertEqual(modules, repeated)
        self.assertEqual(self.state()["avr"], "1")
        self.assertEqual(self.state()["ssh"], "1")
        self.assertEqual(self.state()["pending_commit"], "")
        # C2: cambiar de sesion no cambia la seleccion ni el estado gnome.
        result, gnome = self.install(repo, "--with-gnome", XDG_CURRENT_DESKTOP="ubuntu:GNOME",
                                    XDG_SESSION_TYPE="wayland", TEST_FAIL_MODULE="gnome")
        self.assertEqual(gnome, repeated)
        self.assertEqual(self.state()["gnome"], "0")
        self.assertIn("--with-gnome es un alias histórico sin efecto", result.stdout)
        self.assertFalse(self.graphics_log.exists())
        self.assertEqual((existing / "keep").read_text(), "preserve")
        self.assertEqual((orfs / "active").readlink(), existing)
        self.assertEqual(set(orfs.iterdir()), {existing, orfs / "active"})

    def test_all_optional_modules_selected_and_persisted(self):
        repo = self.repository()
        optional = ("avr", "riscv", "docker", "apache", "ssh")
        _, modules = self.install(repo, *("--with-" + name for name in optional))
        self.assertTrue(set(optional).issubset(modules))
        self.assertNotIn("gnome", modules)
        for name in optional:
            self.assertEqual(modules.count(name), 1)
            self.assertEqual(self.state()[name], "1")
        _, repeated = self.install(repo)
        self.assertEqual(repeated, modules)
        self.assertEqual(self.state()["pending_commit"], "")
        self.assertFalse(self.graphics_log.exists())

    def test_legacy_states_keep_selections(self):
        repo = self.repository()
        path = Path(self.env["XDG_STATE_HOME"]) / "dotfiles/install.state"
        path.parent.mkdir(parents=True)
        for schema in range(1, 5):
            for historical in (0, 1):
                with self.subTest(schema=schema, gnome=historical):
                    text = f"schema={schema}\napplied_commit=\npending_commit=\nriscv=1\ndocker=0\ngnome={historical}\n"
                    if schema >= 2:
                        text += "apache=1\nssh=0\n"
                    if schema >= 3:
                        text += "avr=1\n"
                    if schema >= 4:
                        text += "stm32=1\n"
                    path.write_text(text)
                    _, modules = self.install(repo, "--with-gnome", XDG_CURRENT_DESKTOP="ubuntu:GNOME",
                                              XDG_SESSION_TYPE="wayland", TEST_FAIL_MODULE="gnome")
                    state = self.state()
                    self.assertEqual(state["schema"], "4")
                    self.assertEqual(state["riscv"], "1")
                    self.assertEqual(state["gnome"], str(historical))
                    self.assertEqual(state["stm32"], str(int(schema == 4)))
                    self.assertEqual(state["avr"], str(int(schema >= 3)))
                    self.assertEqual(state["apache"], str(int(schema >= 2)))
                    self.assertTrue({"kitty", "cpp", "python", "hdl", "nvim-tools", "riscv"}.issubset(modules))
                    self.assertNotIn("gnome", modules)
                    self.assertEqual(path.stat().st_mode & 0o777, 0o600)

    def test_interrupted_install_can_resume(self):
        repo = self.repository()
        result, _ = self.install(repo, "--with-docker", TEST_FAIL_MODULE="hdl", check=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.state()["docker"], "1")
        self.assertTrue(self.state()["pending_commit"])
        self.assertEqual(self.state()["applied_commit"], "")
        _, modules = self.install(repo)
        self.assertIn("docker", modules)
        self.assertEqual(self.state()["pending_commit"], "")
        self.assertEqual(self.state()["applied_commit"], self.git(repo, "rev-parse", "HEAD").stdout.strip())

    def test_update_uses_new_commit_and_keeps_options(self):
        self.check_update_from_upstream()

    def test_debian_update_keeps_persistent_options(self):
        self.release.write_text("ID=debian\nVERSION_ID=12\n")
        self.check_update_from_upstream()

    def check_update_from_upstream(self):
        repo = self.repository()
        self.install(repo, "--with-apache", "--with-riscv")
        previous = self.state()["applied_commit"]
        expected = self.advance_fixture_upstream(repo, "upstream")
        self.module_log.unlink()
        result = self.invoke(["bash", str(repo / "bin/dotfiles"), "update"])
        self.assertIn("[DIFERIDO] openroad:", result.stdout)
        self.assertFalse({"openroad", "vlsi-signoff", "orfs"}.intersection(self.module_log.read_text().splitlines()))
        self.assertEqual(self.state()["applied_commit"], expected)
        self.assertEqual(self.state()["pending_commit"], "")
        self.assertTrue({"apache", "riscv", "hdl", "python"}.issubset(self.module_log.read_text().splitlines()))
        record = self.revision_records()[-1]
        self.assertEqual((record["before"], record["previous"], record["after"], record["status"]),
                         (previous, previous, expected, "completed"))

    def advance_fixture_upstream(self, repo, branch, change=None):
        # Solo se crean ramas/commits en este repositorio temporal.
        self.git(repo, "switch", "--quiet", "-c", branch)
        (repo / "README.fixture").write_text(f"nueva revision {branch}\n")
        if change is not None:
            change(repo)
        self.git(repo, "add", ".")
        self.git(repo, "commit", "--quiet", "-m", "new revision")
        expected = self.git(repo, "rev-parse", "HEAD").stdout.strip()
        self.git(repo, "switch", "--quiet", "main")
        self.git(repo, "config", "branch.main.remote", ".")
        self.git(repo, "config", "branch.main.merge", f"refs/heads/{branch}")
        return expected

    def revision_records(self):
        index = Path(self.env["XDG_STATE_HOME"]) / "dotfiles/backups"
        result = []
        for folder in sorted(index.glob("[0-9]*")):
            row = dict(line.split("=", 1) for line in (folder / "meta").read_text().splitlines())
            if row["kind"] == "revision":
                row.update(id=folder.name, status=(folder / "status").read_text().strip())
                result.append(row)
        return result

    def test_update_preserves_local_ahead_and_rejects_divergence(self):
        repo = self.repository()
        self.install(repo)
        original = self.git(repo, "rev-parse", "HEAD").stdout.strip()
        self.git(repo, "branch", "upstream")
        self.git(repo, "config", "branch.main.remote", ".")
        self.git(repo, "config", "branch.main.merge", "refs/heads/upstream")
        (repo / "local.fixture").write_text("commit local que se conserva\n")
        self.git(repo, "add", ".")
        self.git(repo, "commit", "-qm", "local")
        ahead = self.git(repo, "rev-parse", "HEAD").stdout.strip()
        result = self.invoke(["bash", str(repo / "bin/dotfiles"), "update"])
        self.assertIn("se conservan los commits locales", result.stdout)
        self.assertEqual(self.state()["applied_commit"], ahead)
        self.assertEqual(self.git(repo, "rev-parse", "HEAD").stdout.strip(), ahead)
        self.assertEqual(self.revision_records(), [])
        self.git(repo, "switch", "--quiet", "upstream")
        self.assertEqual(self.git(repo, "rev-parse", "HEAD").stdout.strip(), original)
        (repo / "remote.fixture").write_text("divergencia\n")
        self.git(repo, "add", ".")
        self.git(repo, "commit", "-qm", "remote")
        self.git(repo, "switch", "--quiet", "main")
        before = self.state()
        self.module_log.unlink()
        result = self.invoke(["bash", str(repo / "bin/dotfiles"), "update"], check=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("divergieron", result.stderr)
        self.assertEqual(self.state(), before)
        self.assertEqual(self.git(repo, "rev-parse", "HEAD").stdout.strip(), ahead)
        self.assertEqual(self.revision_records(), [])
        self.assertFalse(self.module_log.exists())

    def test_update_validates_candidate_before_fast_forward(self):
        repo = self.repository()
        self.install(repo)
        original = self.git(repo, "rev-parse", "HEAD").stdout.strip()
        before = self.state()
        # El candidato tiene sintaxis valida pero un grafo incompatible.
        def invalid_manifest(candidate):
            manifest = candidate / "setup/modules.conf"
            manifest.write_text(manifest.read_text().replace("cpp|core|base|", "cpp|core|no-existe|"))
        expected = self.advance_fixture_upstream(repo, "incompatible", invalid_manifest)
        self.module_log.unlink()
        result = self.invoke(["bash", str(repo / "bin/dotfiles"), "update"], check=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(f"Validando revision candidata {expected}", result.stdout)
        self.assertIn("fuera de orden", result.stderr)
        self.assertEqual(self.git(repo, "rev-parse", "HEAD").stdout.strip(), original)
        self.assertEqual(self.state(), before)
        self.assertEqual(self.revision_records(), [])
        self.assertFalse(self.module_log.exists())

    def test_update_journal_before_merge_and_incomplete_retry(self):
        repo = self.repository()
        self.install(repo, "--with-avr")
        old = self.state()["applied_commit"]
        target = self.advance_fixture_upstream(repo, "next")
        # Comprobar el orden real: el sustituto de merge observa el journal
        # y state antes de fallar, sin tocar el worktree ni referencias.
        self.executable("git", f'''
for arg in "$@"; do
    if [[ "$arg" == merge && "${{TEST_FAIL_MERGE:-0}}" == 1 ]]; then
        grep -Fxq "applied_commit={old}" "$XDG_STATE_HOME/dotfiles/install.state"
        grep -Fxq "pending_commit={target}" "$XDG_STATE_HOME/dotfiles/install.state"
        grep -Flx "after={target}" "$XDG_STATE_HOME"/dotfiles/backups/*/meta >/dev/null
        printf 'merge observado antes de avanzar\\n' >&2
        exit 97
    fi
done
exec "{GIT}" "$@"
''')
        self.module_log.unlink()
        result = self.invoke(["bash", str(repo / "bin/dotfiles"), "update"], check=False, TEST_FAIL_MERGE="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("merge observado antes de avanzar", result.stderr)
        self.assertEqual(self.git(repo, "rev-parse", "HEAD").stdout.strip(), old)
        self.assertEqual(self.state()["applied_commit"], old)
        self.assertEqual(self.state()["pending_commit"], target)
        self.assertEqual(self.revision_records()[-1]["status"], "prepared")
        self.assertFalse(self.module_log.exists())
        result = self.invoke(["bash", str(repo / "bin/dotfiles"), "update"], check=False, TEST_FAIL_MODULE="hdl")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.git(repo, "rev-parse", "HEAD").stdout.strip(), target)
        self.assertEqual(self.state()["applied_commit"], old)
        self.assertEqual(self.state()["pending_commit"], target)
        self.assertEqual(len(self.revision_records()), 1)
        self.assertEqual(self.revision_records()[0]["status"], "advanced")
        # Reintento sobre la revision ya avanzada. Sin reset ni desinstalacion.
        self.install(repo)
        self.assertEqual(self.state()["applied_commit"], target)
        self.assertEqual(self.state()["pending_commit"], "")
        self.assertEqual(self.state()["avr"], "1")
        self.assertEqual(self.revision_records()[0]["status"], "completed")

    def test_manifest_rejects_dependency_out_of_order(self):
        repo = self.repository()
        manifest = repo / "setup/modules.conf"
        manifest.write_text("git|core|base|git gh|git gh\nbase|core||git|git\n")
        result = self.invoke(["bash", str(repo / "bin/dotfiles"), "install"], check=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("fuera de orden", result.stderr)
        self.assertFalse(self.module_log.exists())
        self.invoke(["bash", str(repo / "bin/dotfiles"), "help"])
        self.invoke(["bash", str(repo / "bin/dotfiles"), "link"])

    def prepare_doctor_fixture(self, repo):
        rows = [line.split("|") for line in (repo / "setup/modules.conf").read_text().splitlines() if line and not line.startswith("#")]
        # El doctor de esta fixture usa herramientas simuladas; OSS real se
        # comprueba aparte con tests/vlsi-smoke.sh y tests/eda.py.
        with (repo / "lib/eda.sh").open("a") as handle:
            handle.write('\ndotfiles_eda_payload() { printf "/fixture/oss\\n"; }\ndotfiles_eda_oss_check() { return 0; }\ndotfiles_pdk_payload_check() { return 0; }\ndotfiles_orfs_payload_check() { return 0; }\ndotfiles_eda_klayout_check() { return 0; }\ndotfiles_eda_native_available() { return 0; }\n')
        self.git(repo, "add", "lib/eda.sh")
        # Conservar gsettings como guardia de llamadas graficas, nunca como
        # herramienta falsa exitosa que oculte una dependencia de doctor.
        commands = {command.split(":", 1)[0] for row in rows if row[1] != "gnome" for command in row[3].split()}
        commands.discard("git")
        for name in commands:
            self.executable(name, '''source "$TEST_VERSIONS"
case "${0##*/}" in
    nvim) if [[ "${1:-}" == --version ]]; then printf 'NVIM %s\\n' "$NVIM_VERSION"; fi ;;
    kitty) printf 'kitty %s\\n' "$KITTY_VERSION" ;;
    serie) printf 'serie %s\\n' "$SERIE_VERSION" ;;
    tree-sitter) printf 'tree-sitter %s\\n' "$TREE_SITTER_VERSION" ;;
    code) printf '%s\\n' "$VSCODE_VERSION" ;;
    zen) printf 'Zen %s\\n' "${ZEN_VERSION/-b/b}" ;;
    fastfetch) printf 'fastfetch %s\\n' "$FASTFETCH_VERSION" ;;
esac
''')
        self.env["TEST_VERSIONS"] = str(repo / "setup/versions.sh")
        font = Path(self.env["XDG_DATA_HOME"]) / "fonts/IosevkaNerdFont"
        font.mkdir(parents=True)
        version = self.shell('source "$1/setup/versions.sh"; printf "%s" "$NERD_FONT_VERSION"').stdout
        (font / ".version").write_text(version)
        (font / "test.ttf").touch()
        lazy = Path(self.env["XDG_DATA_HOME"]) / "nvim/lazy/lazy.nvim/lua/lazy"
        lazy.mkdir(parents=True)
        (lazy / "init.lua").touch()
        # C5: doctor exige repositorios con origen y pin exactos; se crean
        # repositorios locales de prueba, sin descargar Oh My Zsh.
        zsh_root = Path(self.env["HOME"]) / ".oh-my-zsh"
        custom = zsh_root / "custom"
        self.env.update(ZSH=str(zsh_root), ZSH_CUSTOM=str(custom))
        catalog = repo / "setup/zsh-revisions.conf"
        pins = []
        for line in catalog.read_text().splitlines():
            if not line or line.startswith("#"):
                continue
            name, url, _ = line.split("|")
            path = zsh_root if name == "ohmyzsh" else custom / "plugins" / name
            path.mkdir(parents=True)
            self.git(path, "init", "-q", "--template=", "-b", "main")
            if name == "ohmyzsh":
                (path / ".gitignore").write_text("custom/\n")
            (path / "fixture.zsh").write_text("# fixture C5\n")
            self.git(path, "remote", "add", "origin", url)
            self.git(path, "add", ".")
            self.git(path, "commit", "-qm", "zsh fixture")
            pin = self.git(path, "rev-parse", "HEAD").stdout.strip()
            pins.append(f"{name}|{url}|{pin}\n")
        catalog.write_text("".join(pins))
        self.git(repo, "add", "setup/zsh-revisions.conf")
        self.git(repo, "commit", "-qm", "pines Zsh fixture")
        return rows

    def test_doctor_only_requires_selected_components(self):
        repo = self.repository(stubs=False)
        rows = self.prepare_doctor_fixture(repo)
        for row in rows:
            if row[0] == "avr":
                row[3] = "dotfiles-test-avr-absent"
        (repo / "setup/modules.conf").write_text("\n".join("|".join(row) for row in rows) + "\n")
        state = Path(self.env["XDG_STATE_HOME"]) / "dotfiles/install.state"
        state.parent.mkdir(parents=True)
        state.write_text("schema=4\napplied_commit=\npending_commit=\nriscv=0\ndocker=0\ngnome=0\napache=0\nssh=0\navr=0\nstm32=0\n")
        self.invoke(["bash", str(repo / "bin/dotfiles"), "link"])
        environment = dict(DOTFILES_DOCTOR_ALLOW_PENDING="1", TEST_VERSIONS=str(repo / "setup/versions.sh"))
        result = self.invoke(["bash", str(repo / "bin/doctor.sh")], **environment)
        self.assertNotIn("dotfiles-test-avr-absent", result.stdout)
        self.assertNotIn("OK docker:", result.stdout)
        self.assertIn("OK ghdl:", result.stdout)
        self.assertIn("OK python3:", result.stdout)
        state.write_text(state.read_text().replace("avr=0", "avr=1"))
        result = self.invoke(["bash", str(repo / "bin/doctor.sh")], check=False, **environment)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("FALTA dotfiles-test-avr-absent", result.stdout)

    def isolated_core_fixture(self):
        # CLI, manifiesto, bloqueo, estado, enlaces, Git y doctor reales.
        # Solo se sustituyen los instaladores de modulos y las herramientas.
        repo = self.repository(stubs=True, stub_doctor=False)
        self.prepare_doctor_fixture(repo)
        self.executable("getconf", 'printf "glibc 2.39\\n"\n')
        self.executable("uname", 'printf "x86_64\\n"\n')
        self.executable("git", f'exec "{GIT}" "$@"\n')
        for name in ("bash", "dirname", "basename", "realpath", "stat", "readlink", "flock",
                     "mktemp", "mkdir", "cp", "mv", "ln", "rmdir", "rm", "find", "grep",
                     "sed", "sort", "head", "tar", "cat", "awk", "date", "sha256sum"):
            if not (self.bin / name).exists():
                (self.bin / name).symlink_to(shutil.which(name))
        # No hay acceso al gsettings, gnome-shell ni bus grafico del host.
        self.env["PATH"] = str(self.bin)
        self.env["DBUS_SESSION_BUS_ADDRESS"] = ""
        self.env["XDG_RUNTIME_DIR"] = str(self.base / "no-runtime")
        self.env["TEST_FAIL_MODULE"] = "gnome"
        return repo

    def test_install_update_and_real_doctor_ignore_graphical_session(self):
        repo = self.isolated_core_fixture()
        state = Path(self.env["XDG_STATE_HOME"]) / "dotfiles/install.state"
        state.parent.mkdir(parents=True)
        preferences = Path(self.env["XDG_CONFIG_HOME"]) / "dconf/user"
        preferences.parent.mkdir(parents=True)
        preferences.write_bytes(b"atajos ajenos y guts-kitty personalizado\n")
        original = (preferences.read_bytes(), preferences.stat().st_mtime_ns, preferences.stat().st_mode)
        sessions = (
            ("wayland", "ubuntu:GNOME", "wayland", "wayland-0", "", ""),
            ("x11", "GNOME", "x11", "", ":0", ""),
            ("tty", "", "tty", "", "", ""),
            ("ssh", "", "", "", "", "fixture"),
            ("ambiguous", "NOTGNOME", "wayland", "wayland-0", "", ""),
        )
        core = {"kitty", "cpp", "python", "hdl", "nvim-tools"}
        for index, gsettings in enumerate(("no funcional", "ausente")):
            if gsettings == "ausente":
                (self.bin / "gsettings").unlink()
                self.assertIsNone(shutil.which("gsettings", path=self.env["PATH"]))
            for number, (label, desktop, session_type, wayland, display, ssh) in enumerate(sessions):
                # Alternar los dos valores en cada modo de GSettings; la
                # matriz de plan cubre todas las combinaciones.
                historical = (index + number) % 2
                with self.subTest(session=label, gsettings=gsettings, historical=historical):
                    head = self.git(repo, "rev-parse", "HEAD").stdout.strip()
                    state.write_text(
                        f"schema=4\napplied_commit={head}\npending_commit=\nriscv=1\ndocker=1\n"
                        f"gnome={historical}\napache=1\nssh=1\navr=1\nstm32=1\n"
                    )
                    environment = dict(XDG_CURRENT_DESKTOP=desktop, XDG_SESSION_TYPE=session_type,
                                       WAYLAND_DISPLAY=wayland, DISPLAY=display, SSH_CONNECTION=ssh)
                    options = ("--with-gnome",) if historical == 0 else ()
                    result, modules = self.install(repo, *options, **environment)
                    self.assertTrue(core.union({"riscv", "docker", "apache", "ssh", "avr"}).issubset(modules))
                    self.assertEqual(modules[-1], "nvim-tools")
                    self.assertNotIn("gnome", modules)
                    if options:
                        self.assertIn("--with-gnome es un alias histórico sin efecto", result.stdout)
                    self.assertIn("Comprobación Core terminada: 0 requisitos pendientes", result.stdout)
                    expected = self.advance_fixture_upstream(repo, f"upstream-{index}-{number}")
                    self.module_log.unlink()
                    # Siempre pasar el alias en update, incluido el reinicio
                    # sobre la revision nueva. No puede activar el modulo.
                    result = self.invoke(["bash", str(repo / "bin/dotfiles"), "update", "--with-gnome"], **environment)
                    self.assertIn("--with-gnome es un alias histórico sin efecto", result.stdout)
                    self.assertEqual(self.module_log.read_text().splitlines(), modules)
                    self.assertEqual(self.state()["applied_commit"], expected)
                    self.assertEqual(self.state()["pending_commit"], "")
                    self.assertEqual(self.state()["gnome"], str(historical))
                    for key in ("riscv", "docker", "apache", "ssh", "avr", "stm32"):
                        self.assertEqual(self.state()[key], "1")
                    diagnostic = self.invoke(["bash", str(repo / "bin/dotfiles"), "doctor"], **environment).stdout
                    self.assertIn("Comprobación Core terminada: 0 requisitos pendientes", diagnostic)
                    self.assertIn(f"Estado historico GNOME: gnome={historical}", diagnostic)
                    self.assertIn("perfil gráfico no implementado", diagnostic)
                    self.assertNotIn("gsettings", diagnostic)
                    selected = next(line for line in diagnostic.splitlines() if "Módulos seleccionados:" in line).split()
                    self.assertTrue(core.issubset(selected))
                    self.assertNotIn("gnome", selected)
                    self.assertFalse(self.graphics_log.exists(), "Se accedio a GSettings")
                    self.assertEqual((preferences.read_bytes(), preferences.stat().st_mtime_ns, preferences.stat().st_mode), original)

    def test_real_core_doctor_failure_still_prevents_applied_commit(self):
        repo = self.isolated_core_fixture()
        (self.bin / "ghdl").unlink()
        environment = dict(XDG_CURRENT_DESKTOP="ubuntu:GNOME", XDG_SESSION_TYPE="wayland")
        result, modules = self.install(repo, "--with-gnome", check=False, **environment)
        self.assertNotEqual(result.returncode, 0)
        self.assertNotIn("gnome", modules)
        self.assertIn("FALTA ghdl", result.stdout)
        self.assertEqual(self.state()["applied_commit"], "")
        self.assertEqual(self.state()["pending_commit"], self.git(repo, "rev-parse", "HEAD").stdout.strip())
        self.executable("ghdl", "exit 0\n")
        self.install(repo, **environment)
        self.assertEqual(self.state()["pending_commit"], "")
        self.assertEqual(self.state()["applied_commit"], self.git(repo, "rev-parse", "HEAD").stdout.strip())
        self.assertFalse(self.graphics_log.exists())

    def test_deferred_gates_do_not_hide_missing_pdk_or_native_verifiers(self):
        repo = self.isolated_core_fixture()
        with (repo / "lib/eda.sh").open("a") as handle:
            handle.write('\ndotfiles_pdk_payload_check() { [[ "$1" != pdk-sky130 ]]; }\n'
                         'dotfiles_eda_native_available() { return 1; }\n')
        self.git(repo, "add", "lib/eda.sh")
        self.git(repo, "commit", "-qm", "proveedores incompletos fixture")
        result, modules = self.install(repo, check=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("[DIFERIDO] openroad:", result.stdout)
        self.assertIn("pdk-sky130: proveedor administrado incompleto.", result.stdout)
        self.assertIn("Verificadores fisicos nativos incompletos.", result.stdout)
        self.assertTrue({"pdk-sky130", "physical-verification"}.issubset(modules))
        self.assertFalse({"openroad", "vlsi-signoff", "orfs"}.intersection(modules))
        self.assertEqual(self.state()["applied_commit"], "")
        self.assertEqual(self.state()["pending_commit"], self.git(repo, "rev-parse", "HEAD").stdout.strip())

    def test_apt_install_skips_available_packages(self):
        repo = self.repository(stubs=False)
        self.executable("dpkg-query", "printf 'install ok installed\\n'\n")
        self.executable("apt-get", "exit 0\n")
        log = self.base / "apt.log"
        self.shell('source "$1/lib/common.sh"; as_root() { printf "%s\\n" "$*" >> "$TEST_APT_LOG"; }; apt_install_module git', repo=repo, TEST_APT_LOG=str(log))
        self.assertFalse(log.exists())

    def test_apt_update_deduplicates_packages_and_refresh(self):
        repo = self.repository(stubs=False)
        self.executable("apt-get", "exit 0\n")
        log = self.base / "apt.log"
        self.shell('source "$1/lib/common.sh"; as_root() { printf "%s\\n" "$*" >> "$TEST_APT_LOG"; }; apt_install_module base; apt_install_module git; apt_install_module python', repo=repo, TEST_APT_LOG=str(log), DOTFILES_UPDATE="1", DOTFILES_APT_STAMP=str(self.base / "apt-refreshed"), DOTFILES_APT_PACKAGES=str(self.base / "apt-packages"))
        lines = log.read_text().splitlines()
        self.assertEqual(lines.count("apt-get update"), 1)
        packages = [package for line in lines if line.startswith("apt-get install ") for package in line.split()[4:]]
        self.assertEqual(len(packages), len(set(packages)))
        self.assertTrue({"git", "gh", "python3", "nodejs", "npm"}.issubset(packages))

    def test_nvim_preparation_only_repairs_missing_components(self):
        self.executable("tree-sitter", "exit 0\n")
        self.executable("nvim", '''printf '# dotfiles-mason-inventory schema=1\\nfixture\\n' > "$DOTFILES_MASON_INVENTORY"
if [[ "${DOTFILES_NVIM_READONLY:-}" == 1 ]]; then
    printf 'check\\n' >> "$TEST_NVIM_LOG"
    if [[ "$TEST_NVIM_STATE" != plugins-missing ]]; then printf 'ready\\n' > "$DOTFILES_NVIM_PLUGINS_READY"; fi
    [[ "$TEST_NVIM_STATE" == healthy ]]
elif [[ "${DOTFILES_NVIM_INSTALL:-}" == 1 ]]; then
    printf 'restore\\n' >> "$TEST_NVIM_LOG"
else
    printf 'prepare\\n' >> "$TEST_NVIM_LOG"
fi
''')
        log = self.base / "nvim.log"
        for state, expected in (("healthy", ["check"]), ("tools-missing", ["check", "prepare"]), ("plugins-missing", ["check", "restore", "prepare"])):
            with self.subTest(state=state):
                log.unlink(missing_ok=True)
                self.invoke(["bash", str(ROOT / "setup/modules/nvim-tools.sh")], TEST_NVIM_LOG=str(log), TEST_NVIM_STATE=state)
                self.assertEqual(log.read_text().splitlines(), expected)
                inventory = Path(self.env["XDG_STATE_HOME"]) / "dotfiles/mason.inventory.tsv"
                self.assertTrue(inventory.read_text().startswith("# dotfiles-mason-inventory schema=1\n"))
                self.assertEqual(inventory.stat().st_mode & 0o777, 0o600)

    def test_docker_reuses_key_and_repository(self):
        self.check_docker_repository("ID=debian\nVERSION_CODENAME=bookworm\n", "debian", "bookworm")

    def test_docker_preserves_ubuntu_codename_priority(self):
        self.check_docker_repository("ID=ubuntu\nVERSION_CODENAME=ignored\nUBUNTU_CODENAME=noble\n", "ubuntu", "noble")

    def check_docker_repository(self, release_contents, distro, codename):
        repo = self.repository(stubs=False)
        apt_root = self.base / "apt"
        (apt_root / "sources.list.d").mkdir(parents=True)
        release = self.base / "os-release"
        release.write_text(release_contents)
        module = repo / "setup/modules/docker.sh"
        module.write_text(module.read_text().replace("/etc/apt", str(apt_root)).replace("/run/systemd/system", str(self.base / "no-systemd")))
        with (repo / "lib/common.sh").open("a") as file:
            file.write('\n# Solo en la copia de prueba; todos los destinos están aislados.\nas_root() { "$@"; }\n')
        self.executable("dpkg-query", "printf 'install ok installed\\n'\n")
        self.executable("apt-get", 'printf "%s\\n" "$*" >> "$TEST_APT_LOG"\n')
        self.executable("curl", 'printf "key\\n" > "${@: -1}"\nprintf "download\\n" >> "$TEST_CURL_LOG"\n')
        self.executable("docker", "printf 'Docker test\\n'\n")
        apt_log, curl_log = self.base / "apt.log", self.base / "curl.log"
        environment = dict(TEST_APT_LOG=str(apt_log), TEST_CURL_LOG=str(curl_log), DOTFILES_APT_STAMP=str(self.base / "apt-refreshed"))
        stamp = Path(environment["DOTFILES_APT_STAMP"])
        stamp.write_text("indice anterior\n")
        self.invoke(["bash", str(module)], **environment)
        self.assertFalse(stamp.exists(), "Docker debe invalidar el indice al cambiar su repositorio")
        source = apt_root / "sources.list.d/docker.sources"
        initial = source.stat().st_mtime_ns
        self.invoke(["bash", str(module)], **environment)
        self.invoke(["bash", str(module)], DOTFILES_UPDATE="1", **environment)
        self.assertEqual(curl_log.read_text().splitlines(), ["download"])
        self.assertEqual(source.stat().st_mtime_ns, initial)
        self.assertEqual(apt_log.read_text().splitlines().count("update"), 1)
        self.assertIn(f"https://download.docker.com/linux/{distro}", source.read_text())
        self.assertIn(f"Suites: {codename}\n", source.read_text())


if __name__ == "__main__":
    unittest.main(verbosity=2)
