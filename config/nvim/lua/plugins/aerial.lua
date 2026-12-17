return {
  "stevearc/aerial.nvim",
  cmd = { "AerialOpen", "AerialToggle", "AerialNavToggle" },
  keys = { { "<leader>co", "<Cmd>AerialToggle<CR>", desc = "Esquema de símbolos" } },
  opts = { attach_mode = "window", layout = { default_direction = "right" } },
}
