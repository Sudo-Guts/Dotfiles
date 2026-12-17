#!/usr/bin/env bash
set -Eeuo pipefail
repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"

[[ $# == 0 || ( $# == 1 && $1 == --nvim ) ]] || {
    printf 'Uso: dotfiles check [--nvim]\n' >&2
    exit 1
}

mapfile -d '' bash_files < <(find "$repo/bin" "$repo/lib" "$repo/setup" \
    -type f \( -name '*.sh' -o -name dotfiles \) -print0)
for file in "${bash_files[@]}"; do bash -n "$file"; done
if command -v shellcheck >/dev/null; then
    shellcheck -S warning -e SC1091 "${bash_files[@]}"
else
    printf 'ShellCheck no está instalado; se omite ese análisis.\n'
fi

if command -v zsh >/dev/null; then
    while IFS= read -r -d '' file; do zsh -n "$file"; done \
        < <(find "$repo/config/zsh" -type f \( -name '*.zsh' -o -name .zshrc \) -print0)
else
    printf 'Zsh no está instalado; se omite su comprobación de sintaxis.\n'
fi

python3 -B - "$repo" <<'PY'
import ast
import json
from pathlib import Path
import re
import sys
import tomllib

root = Path(sys.argv[1])
jsonc = re.compile(r'"(?:\\.|[^"\\])*"|//[^\n]*|/\*.*?\*/', re.S)
for directory in ("bin", "config", "lib", "setup"):
    for path in sorted((root / directory).rglob("*")):
        if not path.is_file():
            continue
        try:
            if path.suffix == ".py" or path.name == "dotfiles-desktop":
                ast.parse(path.read_bytes(), filename=str(path))
            elif path.suffix == ".toml":
                tomllib.loads(path.read_text())
            elif path.suffix in (".json", ".jsonc"):
                text = path.read_text()
                if path.suffix == ".jsonc" or path == root / "config/vscode/settings.json":
                    text = jsonc.sub(lambda token: token[0] if token[0].startswith('"') else "", text)
                json.loads(text)
        except (SyntaxError, ValueError) as error:
            sys.exit(f"{path.relative_to(root)}: {error}")
PY

if command -v nvim >/dev/null; then
    DOTFILES_CHECK_ROOT="$repo" nvim --clean --headless -i NONE -c 'lua
        local ok, err = pcall(function()
            local root = vim.env.DOTFILES_CHECK_ROOT
            for _, pattern in ipairs({"/config/nvim/**/*.lua", "/setup/*.lua"}) do
                for _, path in ipairs(vim.fn.glob(root .. pattern, false, true)) do
                    assert(loadfile(path))
                end
            end
        end)
        if not ok then print(err); vim.cmd("cquit 1") end
    ' +qa!
elif [[ "${1:-}" == --nvim ]]; then
    printf 'Falta Neovim para verificar la sintaxis Lua.\n' >&2
    exit 1
else
    printf 'Neovim no está instalado; se omite la comprobación de sintaxis Lua.\n'
fi
printf 'Comprobaciones estáticas terminadas.\n'
