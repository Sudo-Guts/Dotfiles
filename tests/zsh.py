#!/usr/bin/env python3
"""C5: repositorios Git reales aislados; red sustituida por remotos locales."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
GIT = shutil.which("git")
BASH = shutil.which("bash")
URL = "https://github.com/ohmyzsh/ohmyzsh.git"


class ZshRevisionTests(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory(prefix="dotfiles-zsh-")
        self.addCleanup(work.cleanup)
        self.base = Path(work.name)
        self.home = self.base / "home con espacios"
        self.home.mkdir()
        self.dest = self.home / "omz"
        self.source = self.base / "upstream"
        self.source.mkdir()
        self.env = {k: v for k, v in os.environ.items() if not k.startswith(("GIT_", "DOTFILES_", "ZSH", "TEST_"))}
        self.env.update(HOME=str(self.home), XDG_CONFIG_HOME=str(self.base / "config"),
                        XDG_DATA_HOME=str(self.base / "data"), XDG_STATE_HOME=str(self.base / "state"),
                        XDG_CACHE_HOME=str(self.base / "cache"), GIT_CONFIG_NOSYSTEM="1",
                        GIT_CONFIG_GLOBAL=str(self.home / ".gitconfig"))
        self.git(self.source, "init", "-q", "--template=", "-b", "main")
        file = self.source / "oh-my-zsh.sh"
        file.write_text("# version uno\n")
        self.git(self.source, "add", ".")
        self.git(self.source, "commit", "-qm", "one")
        self.first = self.git(self.source, "rev-parse", "HEAD").strip()
        file.write_text("# version dos\n")
        self.git(self.source, "commit", "-qam", "two")
        self.second = self.git(self.source, "rev-parse", "HEAD").strip()
        # Red ficticia: Git local resuelve exclusivamente el URL de prueba.
        self.git(self.source, "config", "--global", "url." + self.source.as_uri() + ".insteadOf", URL)
        self.script = '''
source "$1/lib/common.sh"
source "$1/lib/state.sh"
source "$1/lib/links.sh"
source "$1/lib/zsh-revisions.sh"
dotfiles_state_paths
shift
"$@"
'''

    def invoke(self, cmd, ok=True, **extra):
        p = subprocess.run(cmd, env=self.env | extra, cwd=self.base, capture_output=True, text=True, timeout=60)
        self.assertEqual(p.returncode == 0, ok, p.stdout + p.stderr)
        return p.stdout.strip(), p.stderr.strip()

    def git(self, repo, *args):
        return self.invoke([GIT, "-c", "core.hooksPath=/dev/null", "-c", "commit.gpgSign=false",
                            "-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
                            "-C", str(repo), *args])[0]

    def call_helper(self, fn, *args, ok=True, **extra):
        return self.invoke([BASH, "-c", self.script, "fixture", str(ROOT), fn, *map(str, args)], ok, **extra)

    def snapshot(self):
        return {str(p): (p.lstat().st_mode, p.lstat().st_mtime_ns,
                         os.readlink(p) if p.is_symlink() else p.read_bytes() if p.is_file() else None)
                for p in self.base.rglob("*")}

    def test_new_pin_and_repeat(self):
        self.call_helper("dotfiles_zsh_repo_install", self.dest, URL, self.first)
        self.assertEqual(self.git(self.dest, "rev-parse", "HEAD"), self.first)
        self.assertEqual(self.git(self.dest, "status", "--porcelain"), "")
        before = self.snapshot()
        self.call_helper("dotfiles_zsh_repo_install", self.dest, URL, self.first)
        self.assertEqual(self.snapshot(), before)

    def test_fast_forward_and_no_downgrade(self):
        self.call_helper("dotfiles_zsh_repo_install", self.dest, URL, self.first)
        self.call_helper("dotfiles_zsh_repo_install", self.dest, URL, self.second)
        self.assertEqual(self.git(self.dest, "rev-parse", "HEAD"), self.second)
        _, error = self.call_helper("dotfiles_zsh_repo_install", self.dest, URL, self.first, ok=False)
        self.assertIn("no es avance", error)
        self.assertEqual(self.git(self.dest, "rev-parse", "HEAD"), self.second)

    def test_dirty_and_foreign_origin(self):
        self.call_helper("dotfiles_zsh_repo_install", self.dest, URL, self.first)
        file = self.dest / "oh-my-zsh.sh"
        file.write_text("# personal\n")
        before = self.snapshot()
        _, err = self.call_helper("dotfiles_zsh_repo_install", self.dest, URL, self.second, ok=False)
        self.assertIn("Cambios locales", err)
        self.assertEqual(self.snapshot(), before)
        self.git(self.dest, "restore", "oh-my-zsh.sh")
        self.git(self.dest, "remote", "set-url", "origin", "https://github.com/fixture/foreign.git")
        before = self.snapshot()
        _, err = self.call_helper("dotfiles_zsh_repo_install", self.dest, URL, self.second, ok=False)
        self.assertIn("Origin Zsh incorrecto", err)
        self.assertEqual(self.snapshot(), before)

    def test_foreign_directory_and_custom_paths(self):
        self.dest.mkdir()
        (self.dest / "personal").write_text("conservar")
        before = self.snapshot()
        self.call_helper("dotfiles_zsh_repo_install", self.dest, URL, self.first, ok=False)
        self.assertEqual(self.snapshot(), before)

    def test_existing_preflight_is_read_only(self):
        self.call_helper("dotfiles_zsh_repo_install", self.dest, URL, self.first)
        before = self.snapshot()
        out, _ = self.call_helper("dotfiles_zsh_preflight", ZSH=str(self.dest), ZSH_CUSTOM=str(self.home / "custom"))
        self.assertIn(self.first, out)
        self.assertEqual(self.snapshot(), before)
        self.call_helper("dotfiles_zsh_preflight", "1", ok=False, ZSH=str(self.dest), ZSH_CUSTOM=str(self.home / "custom"))
        self.assertEqual(self.snapshot(), before)
        custom = self.base / "config/custom con espacios"
        out, _ = self.call_helper("dotfiles_zsh_preflight", ZSH=str(self.home / "omz nuevo"), ZSH_CUSTOM=str(custom))
        self.assertIn(str(custom / "plugins/zsh-autosuggestions"), out)
        self.assertFalse(custom.exists())
        self.assertEqual(self.snapshot(), before)


if __name__ == "__main__":
    unittest.main(verbosity=2)
