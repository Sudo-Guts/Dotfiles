local filetypes = { "verilog", "systemverilog", "vhdl", "c", "cpp", "python" }

return {
  "nvim-treesitter/nvim-treesitter-context",
  ft = filetypes,
  cmd = "TSContextToggle",
  opts = {
    enable = true,
    max_lines = 3,
    mode = "cursor",
    on_attach = function(buf)
      return vim.tbl_contains(filetypes, vim.bo[buf].filetype) and vim.treesitter.highlighter.active[buf] ~= nil
    end,
  },
}
