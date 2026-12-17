local gks = require("config.nvim.gks").enabled

local icons = require("config.nvim.icons")

return {
  "folke/flash.nvim",
  opts = {},
  keys = {
    {
      gks and "<leader>fj" or "<leader>j",
      function()
        require("flash").jump()
      end,
      mode = { "n", "x", "o" },
      desc = icons.label("jump", "Saltar con Flash"),
    },
    {
      gks and "<leader>fJ" or "<leader>J",
      function()
        require("flash").treesitter()
      end,
      mode = { "n", "x", "o" },
      desc = icons.label("tree", "Selección Treesitter"),
    },
  },
}
