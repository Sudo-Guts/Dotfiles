return {
  "folke/todo-comments.nvim",
  dependencies = { "nvim-lua/plenary.nvim" },
  event = { "BufReadPost", "BufNewFile" },
  cmd = { "TodoQuickFix", "TodoTelescope" },
  keys = { { "<leader>ft", "<Cmd>TodoTelescope<CR>", desc = "Buscar TODO y FIXME" } },
  opts = { signs = false },
}
