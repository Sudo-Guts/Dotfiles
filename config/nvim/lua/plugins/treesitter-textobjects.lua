local function jump(direction, block)
  return function()
    local lang = vim.treesitter.language.get_lang(vim.bo.filetype)
    if not lang or not vim.treesitter.highlighter.active[vim.api.nvim_get_current_buf()] then
      return
    end
    local hdl = lang == "systemverilog" or lang == "vhdl"
    local capture = block and "@block.outer" or (hdl and "@guts.unit.outer" or "@function.outer")
    require("nvim-treesitter-textobjects.move")[direction](capture, "textobjects")
  end
end

return {
  "nvim-treesitter/nvim-treesitter-textobjects",
  main = "nvim-treesitter-textobjects",
  opts = { move = { set_jumps = true } },
  keys = {
    { "<leader>nn", jump("goto_next_start", false), desc = "Siguiente unidad o función" },
    { "<leader>np", jump("goto_previous_start", false), desc = "Anterior unidad o función" },
    { "<leader>nb", jump("goto_next_start", true), desc = "Siguiente bloque" },
    { "<leader>nB", jump("goto_previous_start", true), desc = "Anterior bloque" },
  },
}
