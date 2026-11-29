-- Las descargas solo se solicitan desde el instalador o comandos explícitos.
local checks = dofile(assert(vim.env.DOTFILES_NVIM_CHECK_SCRIPT))
checks.plugins()
require("lazy").load({ plugins = { "mason.nvim", "nvim-treesitter" } })
local ok, err = pcall(function()
    require("config.nvim.tools").install(true)
    require("config.nvim.parsers").install()
end)
local audited, audit_error = pcall(checks.record)
if not ok then error(err) end
if not audited then error(audit_error) end
checks.check()
