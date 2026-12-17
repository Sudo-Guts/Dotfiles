local icons = require("config.nvim.icons")

return {
  "folke/which-key.nvim",
  event = "VeryLazy",
  opts = {
    preset = "modern",
    win = { border = "rounded" },
    icons = {
      mappings = false,
      breadcrumb = "»",
      separator = "",
      group = "+",
      keys = { Space = "󱁐", Tab = "󰌒", Esc = "󱊷" },
    },
    spec = {
      { "<leader>f", group = icons.label("search", "Buscar") },
      { "<leader>g", group = icons.label("git", "Git") },
      { "<leader>c", group = icons.label("code", "Código") },
      {
        "<leader>r",
        group = function()
          local language = require("config.nvim.project").language()
          return language == "cpp" and icons.label("project", "Proyecto C/C++")
            or language and icons.label("project", "Proyecto HDL")
            or icons.label("project", "Proceso")
        end,
      },
      { require("config.nvim.gks").enabled and "<leader>dx" or "<leader>x", group = icons.label("diagnostics", "Diagnósticos") },
      { "<leader>b", group = icons.label("buffers", "Buffers") },
      { "<leader>d", group = icons.label("debug", "Depurar") },
      { require("config.nvim.gks").enabled and "<leader>gh" or "<leader>h", group = icons.label("edit", "Cambios") },
      { "<leader>s", group = icons.label("save", "Sesiones") },
      { "<leader>n", group = "Estructura" },
      { "gz", group = "Delimitadores", mode = { "n", "x" } },
      { "<leader>t", group = icons.label("terminal", "Terminal / vista") },
    },
  },
}
