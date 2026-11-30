return {
  "mason-org/mason.nvim",
  cmd = { "Mason", "DotfilesToolsInstall" },
  opts = {
    PATH = "append",
    registries = { "github:mason-org/mason-registry@2026-11-29-worst-zephyr" },
    system_registries = {},
    registry_cache = { refresh = false },
    ui = { border = "rounded", check_outdated_packages_on_open = false },
  },
  config = function(_, opts)
    require("mason").setup(opts)
    vim.api.nvim_create_user_command("DotfilesToolsInstall", function()
      require("config.nvim.tools").install(false)
    end, { desc = "Instalar herramientas de desarrollo faltantes" })
  end,
}
