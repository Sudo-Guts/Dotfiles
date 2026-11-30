-- Inventario de recibos y desviaciones con Neovim real y herramientas ficticias.
local root = assert(vim.env.DOTFILES_TEST_ROOT)
local temporary = vim.fn.tempname()
vim.fn.mkdir(temporary, "p")
local function write(path, content)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  assert(vim.fn.writefile({ content }, path, "b") == 0)
end
local registry = temporary .. "/registries/github/mason-org/mason-registry/"
write(registry .. "info.json", vim.json.encode({ version = "fixture-registry" }))
write(registry .. "registry.json", "[]")
write(temporary .. "/packages/stylua/mason-receipt.json",
  vim.json.encode({ source = { id = "pkg:github/johnnymorganz/stylua@v2.5.2" }, registry = { version = "fixture-registry" } }))
write(temporary .. "/packages/shfmt/mason-receipt.json",
  vim.json.encode({ primary_source = { id = "pkg:github/mvdan/sh@v3.13.0" }, registry = { version = "old-registry" } }))
package.loaded["mason.settings"] = { current = { install_root_dir = temporary } }
package.loaded["config.nvim.tools"] = {
  status = function()
    return {
      { name = "stylua", target = "v2.5.2", executable = "stylua", version = "2.5.2", path = temporary .. "/bin/stylua", available = true, external = false },
      { name = "shfmt", target = "v3.14.1", executable = "shfmt", version = "v3.13.0", path = temporary .. "/bin/shfmt", available = true, external = false },
      { name = "ruff", target = "0.16.10", executable = "ruff", path = "/usr/bin/ruff", available = true, external = true },
      { name = "debugpy", target = "1.8.22", executable = "debugpy-adapter", path = "", available = false, external = false },
    }
  end,
}
local old_system, probes = vim.system, 0
vim.system = function(args, opts)
  probes = probes + 1
  assert(args[2] == "--version" and opts.timeout == 2000)
  assert(args[1]:find(temporary, 1, true))
  return { wait = function() return { code = 0, stdout = "fixture 2.0.0" } end }
end
local ok, err = pcall(function()
  local tools = dofile(root .. "/config/nvim/lua/config/nvim/tools.lua")
  assert(tools.registry_cache_present() and not tools.registry_locked())
  local audit = dofile(root .. "/setup/mason-audit.lua")
  local rows = audit.collect(false)
  assert(probes == 0)
  assert(rows[2]:find(vim.fn.sha256("[]"), 1, true))
  assert(rows[4]:find("receipt-match", 1, true))
  assert(rows[5]:find("drift", 1, true) and rows[5]:find("old-registry", 1, true))
  assert(rows[6]:find("external-unverified", 1, true))
  assert(rows[7]:find("absent", 1, true))
  local observed = audit.collect(true)
  assert(probes == 2 and observed[4]:find("observed-drift", 1, true))
  local target = temporary .. "/inventory.tsv"
  audit.write(target)
  assert(vim.deep_equal(vim.fn.readfile(target), observed))
  write(registry .. "info.json", vim.json.encode({ version = "2026-11-29-worst-zephyr" }))
  assert(not tools.registry_locked(), "Se aceptaron bytes incorrectos con la etiqueta correcta")
  vim.fn.delete(registry .. "info.json")
  assert(tools.registry_cache_present() and not tools.registry_locked(), "Se acepto un registro incompleto")
  vim.fn.delete(registry .. "registry.json")
  assert(not tools.registry_cache_present() and not tools.registry_locked())
  print("Mason C5: recibos, registro local, desviaciones y consulta sin descargas verificados.")
end)
vim.system = old_system
vim.fn.delete(temporary, "rf")
assert(ok, err)
