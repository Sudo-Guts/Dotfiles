local filetypes = { "verilog", "systemverilog", "vhdl", "c", "cpp", "python" }

return {
  "nvim-treesitter/nvim-treesitter-context",
  ft = filetypes,
  cmd = "TSContextToggle",
  keys = { { "<leader>tc", "<Cmd>TSContextToggle<CR>", desc = "Alternar contexto estructural" } },
  opts = {
    max_lines = 3,
    mode = "cursor",
    on_attach = function(buf)
      return vim.tbl_contains(filetypes, vim.bo[buf].filetype) and vim.treesitter.highlighter.active[buf] ~= nil
    end,
  },
}
