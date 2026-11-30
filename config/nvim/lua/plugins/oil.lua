local icons = require("config.nvim.icons")

return {
  "stevearc/oil.nvim",
  lazy = false,
  dependencies = { "nvim-tree/nvim-web-devicons" },
  keys = {
    { "<leader>e", "<Cmd>Oil<CR>", desc = icons.label("folder", "Explorador") },
    { "<leader>E", "<Cmd>Oil --float<CR>", desc = icons.label("position", "Explorador flotante") },
  },
  opts = {
    default_file_explorer = true,
    view_options = { show_hidden = true },
    skip_confirm_for_simple_edits = false,
  },
}
