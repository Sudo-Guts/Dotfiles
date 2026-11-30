#!/usr/bin/env python3
"""Deteccion y preflight aislados, sin paquetes, red ni cambios del host."""

import json
import os
from pathlib import Path
import shutil
import stat
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
BASH = shutil.which("bash")
GIT = shutil.which("git")

# Gestores y git de plan son sustitutos con lista cerrada de consultas. Una
# operacion mutante deja un marcador y falla; las consultas no escriben.
PLAN_PACKAGES = """#!/usr/bin/env python3
import json, os, sys
from pathlib import Path
name = Path(sys.argv[0]).name
args = sys.argv[1:]
db = json.loads(Path(os.environ["TEST_PLAN_DB"]).read_text())
installed = db.get("installed", {})
candidates = db.get("candidates", {})
owners = db.get("owners", {})
family = os.environ["TEST_PLAN_FAMILY"]
def reject():
    Path(os.environ["TEST_COMMAND_LOG"]).write_text(name + " " + " ".join(args))
    sys.exit(97)
if name in ("dpkg-query", "apt-cache") and family != "apt":
    reject()
if name == "pacman" and family != "pacman":
    reject()
if name == "dpkg-query":
    if len(args) == 4 and args[:3] == ["-W", "-f=${Status}\\\\t${Version}\\\\n", "--"]:
        package = args[3]
        if db.get("query_error"):
            sys.exit(2)
        if package not in installed:
            sys.exit(1)
        print("install ok installed\\t" + installed[package])
    elif len(args) == 3 and args[:2] == ["-S", "--"]:
        if args[2] not in owners:
            sys.exit(1)
        print(owners[args[2]] + ": " + args[2])
    else:
        reject()
elif name == "apt-cache":
    if args[:6] != ["-o", "Dir::Cache::pkgcache=", "-o", "Dir::Cache::srcpkgcache=", "policy", "--"]:
        reject()
    if db.get("index_error"):
        sys.exit(2)
    for p in args[6:]:
        if p in installed or p in candidates:
            print(f"{p}:\\n  Installed: {installed.get(p, '(none)')}\\n  Candidate: {candidates.get(p, '(none)')}")
elif name == "pacman":
    if len(args) != 3 or args[1] != "--":
        reject()
    p = args[2]
    if args[0] == "-T":
        if p not in installed and p not in db.get("provides", []):
            print(p)
            sys.exit(127)
    elif args[0] == "-Q":
        if p not in installed:
            sys.exit(1)
        print(p, installed[p])
    elif args[0] == "-Si":
        if p not in candidates:
            sys.exit(1)
        print("Name            : " + p)
        print("Version         : " + candidates[p])
    elif args[0] == "-Qoq":
        if p not in owners:
            sys.exit(1)
        print(owners[p])
    else:
        reject()
else:
    reject()
"""


class PlatformTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory(prefix="dotfiles-platform-test-")
        self.addCleanup(self.directory.cleanup)
        self.base = Path(self.directory.name)
        self.bin = self.base / "bin"
        self.bin.mkdir()
        self.release = self.base / "os-release"
        self.fallback = self.base / "vendor-release"
        self.release.write_text('ID=ubuntu\nNAME="Ubuntu"\nVERSION_ID="24.04"\n')
        self.env = dict(os.environ)
        for key in tuple(self.env):
            if key.startswith("DOTFILES_"):
                self.env.pop(key)
        self.env.update(HOME=str(self.base / "home with spaces"), XDG_CONFIG_HOME=str(self.base / "config"), XDG_STATE_HOME=str(self.base / "state"), XDG_DATA_HOME=str(self.base / "data"), XDG_CACHE_HOME=str(self.base / "cache"), XDG_CURRENT_DESKTOP="XFCE", DOTFILES_ALLOW_ROOT="1", PATH=f"{self.bin}:{os.environ['PATH']}")
        home = Path(self.env["HOME"])
        home.mkdir()
        (home / ".zshrc").write_text("configuracion personal\n")
        self.executable("uname", "printf 'x86_64\\n'\n")
        for name in ("apt-get", "dpkg-query", "pacman", "sudo", "chsh"):
            self.executable(name, "exit 97\n")

    def executable(self, name, body):
        path = self.bin / name
        path.write_text("#!/usr/bin/env bash\nset -eu\n" + body)
        path.chmod(0o755)

    def invoke(self, arguments, **environment):
        return subprocess.run(arguments, cwd=ROOT, env=self.env | environment, text=True, capture_output=True)

    def detect(self, architecture="x86_64", code=None):
        if code is None:
            code = '''if dotfiles_platform_detect "$2" "$3" "$4"; then
    printf '%s\\n' "$DOTFILES_PLATFORM_ID" "$DOTFILES_PLATFORM_NAME" "$DOTFILES_PLATFORM_VERSION" "$DOTFILES_PLATFORM_ARCH" "$DOTFILES_PLATFORM_PACKAGE_FAMILY" "$DOTFILES_PLATFORM_ID_LIKE" "$DOTFILES_PLATFORM_OS_RELEASE"
else
    printf '%s\\n' "$DOTFILES_PLATFORM_ERROR" >&2
    exit 1
fi'''
        return self.invoke([BASH, "-c", 'source "$1/lib/common.sh"; source "$1/lib/platform.sh"; ' + code, "bash", str(ROOT), str(self.release), str(self.fallback), architecture])

    def repository(self):
        repo = self.base / "repository"
        repo.mkdir()
        for name in ("bin", "lib", "setup", "config"):
            shutil.copytree(ROOT / name, repo / name)
        # Solo la copia temporal inyecta rutas; la CLI de produccion no acepta
        # variables de entorno ni flags para sustituir os-release.
        platform = repo / "lib/platform.sh"
        platform.write_text(platform.read_text().replace("/etc/os-release", str(self.release)).replace("/usr/lib/os-release", str(self.fallback)))
        for arguments in (("init", "--quiet", "--template=", "-b", "dev"), ("add", "."), ("commit", "--quiet", "-m", "fixture")):
            result = self.invoke([GIT, "-c", "core.hooksPath=/dev/null", "-c", "commit.gpgSign=false", "-c", "maintenance.auto=false", "-c", "gc.auto=0", "-c", "user.name=Test", "-c", "user.email=test@example.invalid", "-C", str(repo), *arguments])
            self.assertEqual(result.returncode, 0, result.stderr)
        return repo

    def snapshot(self):
        result = {}
        for path in self.base.rglob("*"):
            info = path.lstat()
            content = os.readlink(path) if path.is_symlink() else path.read_bytes() if stat.S_ISREG(info.st_mode) else None
            result[str(path.relative_to(self.base))] = (info.st_mode, info.st_mtime_ns, content)
        return result

    def guard_commands(self):
        self.env["TEST_COMMAND_LOG"] = str(self.base / "commands.log")
        for name in ("apt-get", "dpkg-query", "pacman", "git", "sudo", "chsh", "ln", "mv", "cp", "flock", "mkdir", "mktemp", "curl"):
            self.executable(name, 'printf "%s\\n" "${0##*/} $*" >> "$TEST_COMMAND_LOG"\nexit 97\n')

    def assert_rejected_without_changes(self, repo, operation, message, *options, **environment):
        before = self.snapshot()
        result = self.invoke([BASH, str(repo / "bin/dotfiles"), operation, *options], **environment)
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn(message, result.stdout + result.stderr)
        self.assertEqual(self.snapshot(), before)
        return result

    def limited_path(self, excluded):
        directory = Path(tempfile.mkdtemp(prefix="limited-bin-", dir=self.base))
        commands = ("bash", "dirname", "basename", "realpath", "uname", "apt-get", "dpkg-query", "git", "flock", "mktemp", "mkdir", "cp", "mv", "ln", "readlink", "rmdir", "rm", "find", "grep", "sed", "sort", "head", "tar", "sudo", "chsh", "stat", "cat", "date", "sha256sum")
        for command in commands:
            if command not in excluded:
                target = shutil.which(command, path=self.env["PATH"])
                self.assertIsNotNone(target, command)
                (directory / command).symlink_to(target)
        return str(directory)

    def test_distribution_fields_and_package_families(self):
        examples = (
            ("ID=arch\nNAME=\"Arch Linux\"\n", "arch", "Arch Linux", "", "pacman"),
            ("ID='ubuntu'\nNAME=Ubuntu\nVERSION_ID='24.04'\n", "ubuntu", "Ubuntu", "24.04", "apt"),
            ('ID=debian\nNAME="Debian GNU/Linux"\nVERSION_ID="13"\n', "debian", "Debian GNU/Linux", "13", "apt"),
            ('ID=linuxmint\nNAME="Linux Mint"\nID_LIKE="ubuntu debian"\n', "linuxmint", "Linux Mint", "", "unknown"),
        )
        for contents, identifier, name, version, family in examples:
            with self.subTest(identifier=identifier):
                self.release.write_text(contents)
                result = self.detect()
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(result.stdout.splitlines()[:5], [identifier, name, version, "x86_64", family])

    def test_architecture_is_identified_without_certifying_it(self):
        for architecture in ("x86_64", "aarch64", "arm64", "riscv64", "ppc64le"):
            with self.subTest(architecture=architecture):
                result = self.detect(architecture)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(result.stdout.splitlines()[3], architecture)

    def test_vendor_fallback_and_primary_precedence(self):
        self.fallback.write_text("ID=arch\n")
        self.assertEqual(self.detect().stdout.splitlines()[0], "ubuntu")
        self.release.unlink()
        result = self.detect()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines()[0], "arch")
        self.assertEqual(result.stdout.splitlines()[6], str(self.fallback))

    def test_invalid_existing_primary_does_not_fall_back(self):
        self.fallback.write_text("ID=debian\n")
        for contents in ("", "NAME=Ubuntu\n", 'ID="ubuntu\n'):
            with self.subTest(contents=contents):
                self.release.write_text(contents)
                self.assertNotEqual(self.detect().returncode, 0)
        self.release.unlink()
        self.release.symlink_to(self.base / "missing-primary")
        self.assertNotEqual(self.detect().returncode, 0)

    def test_missing_and_non_regular_files(self):
        self.release.unlink()
        self.assertIn("No se puede leer", self.detect().stderr)
        self.release.mkdir()
        self.assertNotEqual(self.detect().returncode, 0)

    def test_malformed_data_is_rejected(self):
        examples = ("ID=Ubuntu\n", "ID=ubuntu extra\n", 'ID="ubuntu" "debian"\n', "ID=ubuntu\nVERSION_ID='24.04 invalid'\n", "export ID=ubuntu\n", "ID=ubuntu\r\n", 'ID=ubuntu\nNAME="unterminated\n', 'ID=ubuntu\nNAME="bad\tname"\n', "ID=ubuntu\nVERSION_CODENAME=../../escape\n", "ID=ubu\x00ntu\n")
        for contents in examples:
            with self.subTest(contents=contents):
                self.release.write_text(contents)
                self.assertNotEqual(self.detect().returncode, 0)

    def test_shell_content_is_never_executed(self):
        marker = self.base / "executed"
        examples = (f'ID=ubuntu\nNAME="$(touch {marker})"\n', f"ID=ubuntu\nNAME=`touch {marker}`\n", f"ID=ubuntu;touch {marker}\n")
        for contents in examples:
            with self.subTest(contents=contents):
                self.release.write_text(contents)
                self.assertNotEqual(self.detect().returncode, 0)
                self.assertFalse(marker.exists())
        self.release.write_text(f"ID=ubuntu\nVENDOR_EXTRA=$(touch {marker})\n")
        self.assertEqual(self.detect().returncode, 0)
        self.assertFalse(marker.exists())

    def test_quotes_escapes_comments_and_duplicate_keys(self):
        self.release.write_text('# Datos representativos\n\nID=ubuntu\nID=debian\n' + r'NAME="Debian \"test\" \\ \$literal \`literal"' + '\nVERSION_ID="13"')
        result = self.detect()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines()[0:3], ["debian", 'Debian "test" \\ $literal `literal', "13"])

    def test_detection_is_idempotent_and_clears_stale_results(self):
        code = '''dotfiles_platform_detect "$2" "$3" "$4"
first="$DOTFILES_PLATFORM_ID|$DOTFILES_PLATFORM_VERSION|$DOTFILES_PLATFORM_ARCH|$DOTFILES_PLATFORM_PACKAGE_FAMILY"
dotfiles_platform_detect "$2" "$3" "$4"
[[ "$first" == "$DOTFILES_PLATFORM_ID|$DOTFILES_PLATFORM_VERSION|$DOTFILES_PLATFORM_ARCH|$DOTFILES_PLATFORM_PACKAGE_FAMILY" ]]
if dotfiles_platform_detect "$2.missing" "$3.missing" "$4"; then exit 1; fi
[[ -z "$DOTFILES_PLATFORM_ID" && "$DOTFILES_PLATFORM_PACKAGE_FAMILY" == unknown ]]'''
        before = self.snapshot()
        result = self.detect(code=code)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.snapshot(), before)

    def test_arch_install_update_stop_before_any_effect(self):
        self.release.write_text("ID=arch\n")
        repo = self.repository()
        self.guard_commands()
        for operation in ("install", "update"):
            for existing_state in (False, True):
                with self.subTest(operation=operation, existing_state=existing_state):
                    state = Path(self.env["XDG_STATE_HOME"]) / "dotfiles/install.state"
                    if existing_state:
                        state.parent.mkdir(parents=True, exist_ok=True)
                        state.write_text("estado anterior que no debe leerse ni migrarse\n")
                        state.chmod(0o640)
                    else:
                        state.unlink(missing_ok=True)
                    options = ("--with-docker", "--migrate-state", "--change-shell") if operation == "install" else ("--with-avr",)
                    self.assert_rejected_without_changes(repo, operation, "GHDL es obligatorio", *options)

    def test_unknown_derivative_rejects_all_mutations(self):
        self.release.write_text('ID=linuxmint\nID_LIKE="ubuntu debian"\n')
        repo = self.repository()
        self.guard_commands()
        for operation in ("install", "update", "link"):
            with self.subTest(operation=operation):
                self.assert_rejected_without_changes(repo, operation, "ID=linuxmint")

    def test_missing_or_malformed_release_blocks_mutations(self):
        repo = self.repository()
        self.guard_commands()
        for contents in (None, "ID=ubuntu\ninvalid command\n", ""):
            if contents is None:
                self.release.unlink()
            else:
                self.release.write_text(contents)
            for operation in ("install", "update", "link"):
                with self.subTest(contents=contents, operation=operation):
                    self.assert_rejected_without_changes(repo, operation, "[error]")

    def test_unsupported_architecture_blocks_install_update_only(self):
        repo = self.repository()
        self.executable("uname", "printf 'riscv64\\n'\n")
        self.guard_commands()
        for operation in ("install", "update"):
            with self.subTest(operation=operation):
                self.assert_rejected_without_changes(repo, operation, "Arquitectura no contemplada")

    def test_environment_cannot_override_platform(self):
        self.release.write_text("ID=arch\n")
        repo = self.repository()
        self.guard_commands()
        fake = self.base / "fake-ubuntu"
        fake.write_text("ID=ubuntu\n")
        self.assert_rejected_without_changes(repo, "install", "backend Pacman", DOTFILES_OS_RELEASE=str(fake), DOTFILES_PLATFORM_ID="ubuntu", DOTFILES_PLATFORM_PACKAGE_FAMILY="apt", DOTFILES_PLATFORM_ARCH="x86_64")

    def test_missing_backend_command_fails_without_writes(self):
        repo = self.repository()
        for command in ("apt-get", "dpkg-query"):
            with self.subTest(command=command):
                path = self.limited_path({command})
                self.assert_rejected_without_changes(repo, "install", f"falta el requisito minimo {command}", PATH=path)

    def test_preflight_does_not_require_tools_installed_by_base(self):
        repo = self.repository()
        path = self.limited_path(set())
        before = self.snapshot()
        result = self.invoke([BASH, "-c", 'source "$1/lib/common.sh"; source "$1/lib/platform.sh"; dotfiles_platform_preflight install', "bash", str(repo)], PATH=path)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(self.snapshot(), before)

    def test_missing_bootstrap_requirement_fails_before_lock(self):
        repo = self.repository()
        path = self.limited_path({"flock"})
        self.assert_rejected_without_changes(repo, "update", "falta el requisito minimo flock", PATH=path)

    def test_change_shell_is_validated_before_state(self):
        repo = self.repository()
        path = self.limited_path({"chsh"})
        self.assert_rejected_without_changes(repo, "install", "falta chsh", "--change-shell", PATH=path)

    def test_arch_link_needs_neither_backend_nor_supported_binary_architecture(self):
        self.release.write_text("ID=arch\n")
        repo = self.repository()
        self.executable("uname", "printf 'riscv64\\n'\n")
        path = self.limited_path({"apt-get", "dpkg-query", "pacman", "git", "sudo"})
        result = self.invoke([BASH, str(repo / "bin/dotfiles"), "link"], PATH=path)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        home = Path(self.env["HOME"])
        self.assertTrue((home / ".zshrc").is_symlink())
        backups = list(home.glob(".zshrc.backup.*/original"))
        self.assertEqual(len(backups), 1)
        self.assertEqual(backups[0].read_text(), "configuracion personal\n")
        before = self.snapshot()
        result = self.invoke([BASH, str(repo / "bin/dotfiles"), "link"], PATH=path)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.snapshot(), before)
        # C3 comparte bloqueo/indice tambien para link, sin instalar Core.
        self.assertFalse((Path(self.env["XDG_STATE_HOME"]) / "dotfiles/install.state").exists())
        self.assertTrue((Path(self.env["XDG_STATE_HOME"]) / "dotfiles/backups").is_dir())

    def test_unknown_platform_keeps_help_static_check_and_diagnostics(self):
        self.release.write_text("ID=unknown\n")
        repo = self.repository()
        # Incluso --version puede crear datos auxiliares de Neovim. Este caso
        # valida la CLI/doctor con un sustituto, no el runtime del editor.
        self.executable("nvim", "printf 'NVIM v0.12.5\\n'\n")
        (repo / "bin/check.sh").write_text("#!/usr/bin/env bash\nprintf 'static check reached\\n'\n")
        for arguments in (("help",), ("--help",), ("install", "--help"), ("update", "--help")):
            result = self.invoke([BASH, str(repo / "bin/dotfiles"), *arguments])
            self.assertEqual(result.returncode, 0, result.stderr)
        result = self.invoke([BASH, str(repo / "bin/dotfiles"), "check"])
        self.assertEqual(result.stdout, "static check reached\n")
        before = self.snapshot()
        result = self.invoke([BASH, str(repo / "bin/dotfiles"), "doctor"])
        self.assertIn("ID=unknown", result.stdout)
        self.assertIn("solo se ejecuta el diagnostico", result.stdout)
        self.assertIn("pendientes", result.stdout)
        self.assertEqual(self.snapshot(), before)



    def plan_fixture(self, identifier="ubuntu", version="24.04", codename="noble", glibc="2.39"):
        self.release.write_text(f"ID={identifier}\nVERSION_ID={version}\nVERSION_CODENAME={codename}\n")
        repo = self.repository()
        for key, value in (("branch.dev.remote", "."), ("branch.dev.merge", "refs/heads/dev")):
            result = self.invoke([GIT, "-C", str(repo), "config", key, value])
            self.assertEqual(result.returncode, 0, result.stderr)
        self.env.update(TEST_COMMAND_LOG=str(self.base / "forbidden.log"),
                        TEST_REAL_GIT=GIT, TEST_PLAN_DB=str(self.base / "plan.json"),
                        TEST_PLAN_FAMILY="pacman" if identifier == "arch" else "apt",
                        TEST_PLAN_GLIBC=glibc, TEST_PLAN_ARCH="x86_64")
        self.plan_db(candidates={"neovim": "0.9.5-6ubuntu2", "kitty": "0.32.2-1ubuntu0.4",
                                 "tree-sitter-cli": "0.20.8-5", "nodejs": "18.19.1+dfsg-6ubuntu5",
                                 "ghdl": "4.1.0+dfsg-0ubuntu2.1", "gtkwave": "3.3.116-1",
                                 "gcc": "13.2.0-1", "git": "1:2.43.0-1"})
        for name in ("apt-get", "sudo", "curl", "wget", "chsh", "ln", "mv", "cp",
                     "flock", "mkdir", "mktemp", "rm", "rmdir", "touch", "gsettings", "systemctl"):
            self.executable(name, 'printf "%s\\n" "${0##*/} $*" > "$TEST_COMMAND_LOG"\nexit 97\n')
        for name in ("apt-cache", "dpkg-query", "pacman"):
            path = self.bin / name
            path.write_text(PLAN_PACKAGES)
            path.chmod(0o755)
        self.executable("uname", 'printf "%s\\n" "$TEST_PLAN_ARCH"\n')
        self.executable("getconf", '[[ "$*" == GNU_LIBC_VERSION ]]\nprintf "glibc %s\\n" "$TEST_PLAN_GLIBC"\n')
        self.executable("git", '''if [[ "${GIT_OPTIONAL_LOCKS:-}" == 0 && "${GIT_NO_LAZY_FETCH:-}" == 1 &&
      "$1" == -c && "$2" == core.fsmonitor=false && "$3" == -C ]]; then
    if [[ "${TEST_PLAN_PARTIAL:-0}" == 1 && ( "$5" != config || "$6" != --get-regexp ) ]]; then
        printf "git object query in partial clone %s\\n" "$*" > "$TEST_COMMAND_LOG"
        exit 97
    fi
    case "$5" in
        rev-parse|symbolic-ref|status|cat-file|merge-base) exec "$TEST_REAL_GIT" "$@" ;;
        config)
            if [[ "$6" == --get || "$6" == --get-regexp ||
                  ( "$6" == --file && "$8" == --no-includes && "$9" == --null && "${10:-}" == --get-regexp ) ||
                  ( "$6" == --null && "$7" == --show-scope && "$8" == --show-origin && "$9" == --get-all ) ]]; then
                exec "$TEST_REAL_GIT" "$@"
            fi ;;
    esac
fi
printf "git %s\\n" "$*" > "$TEST_COMMAND_LOG"
exit 97
''')
        for command in ("bash", "python3", "dirname", "basename", "realpath", "stat", "readlink",
                        "grep", "sed", "sort", "head", "find", "tar", "cat", "date", "sha256sum"):
            (self.bin / command).symlink_to(shutil.which(command))
        self.env["PATH"] = str(self.bin)
        return repo

    def plan_db(self, **values):
        Path(self.env["TEST_PLAN_DB"]).write_text(json.dumps(values))

    def plan_run(self, repo, *options, expected=0, operation="plan", **environment):
        before = self.snapshot()
        result = self.invoke([BASH, str(repo / "bin/dotfiles"), operation, *options], **environment)
        self.assertEqual(result.returncode, expected, result.stdout + result.stderr)
        self.assertEqual(self.snapshot(), before, "Plan/preflight cambio un archivo o referencia")
        self.assertFalse(Path(self.env["TEST_COMMAND_LOG"]).exists(), "Se ejecuto un comando mutante")
        return result.stdout + result.stderr

    def test_pending_physical_gates_do_not_block_core_plan(self):
        repo = self.plan_fixture()
        # Incluso si hay un ejecutable externo, plan no lo ejecuta ni lo aprueba.
        for tool in ("openroad", "sta"):
            self.executable(tool, 'printf "unexpected" > "$TEST_COMMAND_LOG"\nexit 97\n')
        output = self.plan_run(repo)
        for text in ("[DIFERIDO] openroad:", "[PENDIENTE DE VALIDACION] vlsi-signoff:",
                     "[EXPERIMENTAL] orfs:", "0 bloqueos.", "sin proveedor validado; no ejecutado"):
            self.assertIn(text, output)
        selected = next(line for line in output.splitlines() if "Seleccion efectiva:" in line).split()
        for name in ("oss-cad", "pdk-gf180", "pdk-sky130", "klayout-python", "physical-verification"):
            self.assertIn(name, selected)
        self.assertFalse({"openroad", "vlsi-signoff", "orfs"}.intersection(selected))

    def test_missing_physical_gate_is_not_implicit_approval(self):
        repo = self.plan_fixture()
        gate = repo / "setup/vlsi-gates.conf"
        gate.write_text(gate.read_text().replace("openroad|pending|", "openroad|ready|"))
        result = self.invoke([GIT, "-C", str(repo), "-c", "user.name=Test",
                              "-c", "user.email=test@example.invalid", "commit", "-qam", "invalid gate"])
        self.assertEqual(result.returncode, 0, result.stderr)
        for operation in ("plan", "install", "update"):
            output = self.plan_run(repo, expected=1, operation=operation)
            self.assertIn("Decision VLSI invalida: openroad", output)

    def test_plan_noble_providers_and_selection_without_side_effects(self):
        repo = self.plan_fixture()
        output = self.plan_run(repo, "--with-avr", "--with-ssh", "--with-gnome",
                               "--change-shell", XDG_CURRENT_DESKTOP="ubuntu:GNOME")
        for value in ("ID=ubuntu", "Codename: noble", "Rama: dev", "Upstream local: dev",
                      "Opcionales solicitados: avr ssh", "Selecciones persistentes: ninguna",
                      "Paquete ghdl: no registrado como instalado/satisfecho; candidato local=4.1.0",
                      "proveedor nativo incompatible (0.9.5-6ubuntu2",
                      "proveedor nativo incompatible (0.32.2-1ubuntu0.4",
                      "proveedor nativo incompatible (0.20.8-5", "GLIBC_2.39",
                      "glibc detectada: 2.39", "Cambio de shell solicitado", "0 bloqueos."):
            self.assertIn(value, output)
        selected = next(line for line in output.splitlines() if "Seleccion efectiva:" in line)
        for name in ("kitty", "cpp", "python", "hdl", "avr", "ssh", "nvim-tools"):
            self.assertIn(name, selected.split())
        self.assertNotIn("gnome", selected.split())
        self.assertIn("--with-gnome es un alias histórico sin efecto", output)
        self.assertIn("GNOME: capacidad grafica independiente de Core; perfil grafico no implementado", output)
        self.assertIn("Estado historico GNOME: sin estado previo", output)
        self.assertNotIn("Comando gsettings", output)

    def test_plan_bookworm_blocks_incompatible_required_artifact_before_writes(self):
        repo = self.plan_fixture("debian", "12", "bookworm", "2.36")
        output = self.plan_run(repo, expected=1)
        self.assertIn("treesitter-cli: artefacto incompatible con glibc 2.36 (requiere 2.39)", output)
        for operation in ("install", "update"):
            self.assertIn("artefacto incompatible", self.plan_run(repo, expected=1, operation=operation))

    def test_plan_trixie_and_arm64_do_not_inherit_bookworm_block(self):
        repo = self.plan_fixture("debian", "13", "trixie", "2.41")
        output = self.plan_run(repo)
        self.assertIn("Codename: trixie", output)
        self.assertNotIn("artefacto incompatible", output)
        self.release.write_text("ID=debian\nVERSION_ID=12\nVERSION_CODENAME=bookworm\n")
        output = self.plan_run(repo, expected=1, TEST_PLAN_ARCH="aarch64", TEST_PLAN_GLIBC="2.36")
        self.assertIn("tree-sitter-cli-linux-arm64.zip", output)
        self.assertNotIn("GLIBC_2.39", output)
        self.assertIn("oss-cad: sin artefacto para arquitectura aarch64", output)

    def test_plan_arch_reports_pending_providers_and_native_candidates(self):
        repo = self.plan_fixture("arch", "", "", "2.42")
        self.plan_db(installed={"git": "2.50.0-1"}, candidates={"gtkwave": "3.3.116-2"}, provides=["xz"])
        (self.bin / "gsettings").unlink()
        session = dict(XDG_CURRENT_DESKTOP="ubuntu:GNOME", XDG_SESSION_TYPE="wayland")
        output = self.plan_run(repo, "--with-riscv", "--with-docker", "--with-gnome", expected=1, **session)
        for value in ("familia=pacman", "GHDL es obligatorio", "hdl: proveedor pendiente",
                      "riscv: proveedor pendiente", "docker: proveedor pendiente",
                      "Paquete git: instalado/satisfecho 2.50.0-1",
                      "Paquete xz: instalado/satisfecho por proveedor", "candidato local=3.3.116-2"):
            self.assertIn(value, output)
        selected = next(line for line in output.splitlines() if "Seleccion efectiva:" in line).split()
        self.assertNotIn("gnome", selected)
        self.assertIn("hdl", selected)
        for operation in ("install", "update"):
            self.assertIn("GHDL es obligatorio", self.plan_run(repo, "--with-gnome", operation=operation, expected=1, **session))
        (self.bin / "pacman").unlink()
        self.assertIn("falta el requisito minimo pacman", self.plan_run(repo, expected=1))

    def test_plan_architecture_and_missing_managers(self):
        repo = self.plan_fixture()
        output = self.plan_run(repo, expected=1, TEST_PLAN_ARCH="riscv64")
        self.assertIn("Arquitectura no contemplada", output)
        self.assertIn("sin artefacto declarado para riscv64", output)
        for binary in ("apt-get", "dpkg-query"):
            (self.bin / binary).unlink()
            self.assertIn(f"falta el requisito minimo {binary}", self.plan_run(repo, expected=1))

    def test_plan_unknown_local_indices_and_query_error_remain_unknown(self):
        repo = self.plan_fixture()
        self.plan_db(index_error=True, query_error=True)
        output = self.plan_run(repo)
        self.assertIn("Paquete ghdl: estado de instalacion desconocido; candidato desconocido en indices locales", output)
        self.assertIn("no se afirma que no exista", output)
        self.plan_db(candidates={"ghdl": "(none)"})
        self.assertIn("sin candidato local (policy informa none)", self.plan_run(repo))
        (self.bin / "apt-cache").unlink()
        self.assertIn("candidato desconocido en indices locales", self.plan_run(repo))

    def test_plan_uses_native_version_metadata_but_never_executes_binary(self):
        repo = self.plan_fixture("debian", "12", "bookworm", "2.36")
        self.executable("tree-sitter", 'printf "binary executed\\n" > "$TEST_COMMAND_LOG"\nexit 97\n')
        path = str(self.bin / "tree-sitter")
        for version, expected in (("0.20.8-5", 1), ("0.27.0-1", 0)):
            with self.subTest(version=version):
                self.plan_db(installed={"tree-sitter-cli": version}, owners={path: "tree-sitter-cli"})
                output = self.plan_run(repo, expected=expected)
                self.assertIn(f"version de paquete asociada={version}", output)
                if expected == 0:
                    self.assertIn("version de paquete compatible", output)
        self.plan_db()
        output = self.plan_run(repo)
        self.assertIn("ejecutable existente con version desconocida", output)
        self.assertIn("artefacto incompatible", output)

    def test_plan_rejects_known_incompatible_node_and_invalid_target_version(self):
        repo = self.plan_fixture()
        self.executable("node", 'printf "binary executed\\n" > "$TEST_COMMAND_LOG"\nexit 97\n')
        self.plan_db(installed={"nodejs": "12.22.0-1"}, owners={str(self.bin / "node"): "nodejs"})
        self.assertIn("Node 12.22.0 no cumple", self.plan_run(repo, expected=1))
        self.assertIn("Node 12.22.0 no cumple", self.plan_run(repo, expected=1, operation="install"))
        self.plan_db()
        self.assertIn("objetivo upstream v0.25.0 no cumple", self.plan_run(repo, expected=1, TREE_SITTER_VERSION="v0.25.0"))

    def test_plan_preserves_all_historical_state_formats_and_migration(self):
        repo = self.plan_fixture()
        state = Path(self.env["XDG_STATE_HOME"]) / "dotfiles/install.state"
        state.parent.mkdir(parents=True)
        for schema in range(1, 5):
            with self.subTest(schema=schema):
                text = f"schema={schema}\napplied_commit=\npending_commit=\nriscv=1\ndocker=0\ngnome=1\n"
                if schema >= 2:
                    text += "apache=1\nssh=0\n"
                if schema >= 3:
                    text += "avr=1\n"
                if schema >= 4:
                    text += "stm32=1\n"
                state.write_text(text)
                output = self.plan_run(repo, "--with-ssh")
                self.assertIn("Selecciones persistentes: riscv", output)
                persistent = next(line for line in output.splitlines() if "Selecciones persistentes:" in line)
                self.assertNotIn("gnome", persistent.split())
                self.assertIn("Estado historico GNOME: gnome=1 (no autoriza cambios graficos)", output)
                selected = next(line for line in output.splitlines() if "Seleccion efectiva:" in line).split()
                self.assertIn("riscv", selected)
                self.assertIn("ssh", selected)
                self.assertNotIn("gnome", selected)
                self.assertNotIn("stm32", selected)
                self.assertEqual("avr" in selected, schema >= 3)
                self.assertEqual("apache" in selected, schema >= 2)
        state.write_text(text.replace("applied_commit=\n", "applied_commit=" + "a"*40 + "\n"))
        self.assertIn("falta historial Git", self.plan_run(repo, expected=1))
        self.assertIn("Migracion explicita prevista", self.plan_run(repo, "--migrate-state"))

    def test_plan_invalid_state_is_not_reset(self):
        repo = self.plan_fixture()
        state = Path(self.env["XDG_STATE_HOME"]) / "dotfiles/install.state"
        state.parent.mkdir(parents=True)
        for value in (b"schema=99\n", b"schema=1\n\0", b"schema=4\nriscv=1\n"):
            state.write_bytes(value)
            output = self.plan_run(repo, expected=1)
            self.assertIn("estado invalido", output)
            self.assertIn("Dictamen:", output)

    def test_plan_destination_conflicts_before_apply_or_lock(self):
        repo = self.plan_fixture()
        config = Path(self.env["XDG_CONFIG_HOME"])
        config.write_text("no es un directorio\n")
        for operation in ("plan", "install", "update"):
            self.assertIn("Directorio requerido no utilizable", self.plan_run(repo, operation=operation, expected=1))
        config.unlink()
        self.assertIn("Ruta HOME/XDG protegida", self.plan_run(repo, expected=1, XDG_CONFIG_HOME=str(repo / "config")))
        self.assertIn("Ruta HOME/XDG no absoluta", self.plan_run(repo, expected=1, XDG_DATA_HOME="relative"))
        config.mkdir()
        destination = config / "nvim"
        destination.write_text("configuracion anterior\n")
        # Simular un UID distinto sin chown ni privilegios.
        actual_stat = str((self.bin / "stat").resolve())
        (self.bin / "stat").unlink()
        self.executable("stat", f'if [[ "${{@: -1}}" == "$XDG_CONFIG_HOME/nvim" ]]; then printf "99999\\n"; else exec "{actual_stat}" "$@"; fi\n')
        self.assertIn("Propietario incompatible", self.plan_run(repo, expected=1))
        self.assertIn("Propietario incompatible", self.plan_run(repo, expected=1, operation="install"))

    @unittest.skipIf(os.geteuid() == 0, "Los permisos efectivos se verifican como usuario normal")
    def test_plan_checks_real_permissions_and_normal_user(self):
        repo = self.plan_fixture()
        self.assertIn(f"Usuario UID={os.geteuid()}", self.plan_run(repo, DOTFILES_ALLOW_ROOT="0"))
        config = Path(self.env["XDG_CONFIG_HOME"])
        config.mkdir(mode=0o500)
        try:
            self.assertIn("Directorio requerido no utilizable", self.plan_run(repo, expected=1, DOTFILES_ALLOW_ROOT="0"))
        finally:
            config.chmod(0o700)

    def test_plan_reports_dirty_repository_without_refreshing_index(self):
        repo = self.plan_fixture()
        (repo / "untracked").write_text("local")
        self.assertIn("Hay cambios locales", self.plan_run(repo, expected=1))
        (repo / "untracked").unlink()
        # Cambio de mtime del archivo seguido por status. El indice no debe
        # refrescarse en disco incluso si Git detecta contenido identico.
        path = repo / "setup/modules.conf"
        info = path.stat()
        os.utime(path, ns=(info.st_atime_ns, info.st_mtime_ns + 10_000_000_000))
        self.assertIn("Arbol Git limpio", self.plan_run(repo))

    def test_partial_clone_is_rejected_before_git_object_queries(self):
        repo = self.plan_fixture()
        def configure(key, value):
            result = self.invoke([GIT, "-C", str(repo), "config", key, value])
            self.assertEqual(result.returncode, 0, result.stderr)
        configure("remote.origin.promisor", "false")
        self.assertIn("Arbol Git limpio", self.plan_run(repo))
        configure("remote.origin.promisor", "true")
        for operation in ("plan", "install", "update"):
            with self.subTest(operation=operation):
                output = self.plan_run(repo, expected=1, operation=operation, TEST_PLAN_PARTIAL="1")
                self.assertIn("Clon parcial detectado", output)
        configure("remote.origin.promisor", "false")
        configure("extensions.partialClone", "origin")
        self.assertIn("Clon parcial detectado", self.plan_run(repo, expected=1, TEST_PLAN_PARTIAL="1"))

    def test_plan_is_independent_of_desktop_and_historical_gnome(self):
        repo = self.plan_fixture()
        state = Path(self.env["XDG_STATE_HOME"]) / "dotfiles/install.state"
        state.parent.mkdir(parents=True)
        # La foto completa de plan_run incluye preferencias ficticias, el
        # estado anterior y .git. Ninguna llamada a gsettings esta permitida.
        preferences = Path(self.env["XDG_CONFIG_HOME"]) / "dconf/user"
        preferences.parent.mkdir(parents=True)
        preferences.write_bytes(b"atajos personales; guts-kitty personalizado\n")
        sessions = (
            ("wayland", "ubuntu:GNOME", "wayland", "wayland-0", "", ""),
            ("x11", "GNOME", "x11", "", ":0", ""),
            ("tty", "", "tty", "", "", ""),
            ("ssh", "", "", "", "", "fixture"),
            ("ambiguous", "NOTGNOME", "wayland", "wayland-0", "", ""),
        )
        reference = {}
        for gsettings in ("no funcional", "ausente"):
            if gsettings == "ausente":
                (self.bin / "gsettings").unlink()
                self.assertIsNone(shutil.which("gsettings", path=self.env["PATH"]))
            for historical in (0, 1):
                state.write_text(
                    "schema=4\napplied_commit=\npending_commit=\nriscv=1\ndocker=0\n"
                    f"gnome={historical}\napache=0\nssh=1\navr=0\nstm32=1\n"
                )
                for label, desktop, session_type, wayland, display, ssh in sessions:
                    with self.subTest(gsettings=gsettings, historical=historical, session=label):
                        output = self.plan_run(
                            repo, "--with-gnome", "--with-avr",
                            XDG_CURRENT_DESKTOP=desktop, XDG_SESSION_TYPE=session_type,
                            WAYLAND_DISPLAY=wayland, DISPLAY=display, SSH_CONNECTION=ssh,
                            DBUS_SESSION_BUS_ADDRESS="", XDG_RUNTIME_DIR=str(self.base / "runtime"),
                        )
                        self.assertIn("0 bloqueos.", output)
                        self.assertIn("Selecciones persistentes: riscv ssh stm32", output)
                        self.assertIn(f"Estado historico GNOME: gnome={historical}", output)
                        self.assertIn("--with-gnome es un alias histórico sin efecto", output)
                        selected = next(line for line in output.splitlines() if "Seleccion efectiva:" in line).split()
                        self.assertTrue({"kitty", "cpp", "python", "hdl", "nvim-tools", "avr", "riscv", "ssh"}.issubset(selected))
                        self.assertNotIn("gnome", selected)
                        self.assertNotIn("stm32", selected)
                        self.assertNotIn("Comando gsettings", output)
                        # Con el mismo estado, el plan completo es identico
                        # en todas las sesiones y con/sin GSettings.
                        self.assertEqual(output, reference.setdefault(historical, output))


if __name__ == "__main__":
    unittest.main(verbosity=2)
