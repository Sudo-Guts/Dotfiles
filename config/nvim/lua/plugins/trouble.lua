local icons = require("utils.icons")

return {
  "folke/trouble.nvim",
  cmd = "Trouble",
  opts = {},
  keys = {
    {
      "<leader>cdx",
      "<Cmd>Trouble diagnostics toggle<CR>",
      desc = icons.label("diagnostics", "Diagnósticos del proyecto"),
    },
    {
      "<leader>cdb",
      "<Cmd>Trouble diagnostics toggle filter.buf=0<CR>",
      desc = icons.label("diagnostics", "Diagnósticos del buffer"),
    },
    { "<leader>cdq", "<Cmd>Trouble qflist toggle<CR>", desc = icons.label("log", "Quickfix") },
    { "<leader>cdl", "<Cmd>Trouble loclist toggle<CR>", desc = icons.label("log", "Lista local") },
    {
      "<leader>cs",
      "<Cmd>Trouble symbols toggle focus=false<CR>",
      desc = icons.label("symbols", "Símbolos"),
    },
    {
      "<leader>cL",
      "<Cmd>Trouble lsp toggle<CR>",
      desc = icons.label("references", "Referencias y definiciones"),
    },
  },
}
