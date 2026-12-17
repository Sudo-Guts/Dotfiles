return {
  "nvim-mini/mini.ai",
  event = "VeryLazy",
  opts = function()
    local ts = require("mini.ai").gen_spec.treesitter
    return {
      n_lines = 100,
      mappings = { goto_left = "", goto_right = "" },
      custom_textobjects = {
        F = ts({ a = "@function.outer", i = "@function.inner" }),
        B = ts({ a = "@block.outer", i = "@block.inner" }),
        U = ts({ a = "@guts.unit.outer", i = "@guts.unit.inner" }),
      },
    }
  end,
}
