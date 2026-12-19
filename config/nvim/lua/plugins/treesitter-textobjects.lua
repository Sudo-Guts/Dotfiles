local filetypes = { "verilog", "systemverilog", "vhdl", "c", "cpp", "python" }

local function jump(key, direction, block)
  return function()
    local lang = vim.treesitter.language.get_lang(vim.bo.filetype)
    if not lang or not vim.treesitter.highlighter.active[vim.api.nvim_get_current_buf()] then
      if block then
        vim.cmd(direction == "goto_next_start" and "bnext" or "bprevious")
      else
        vim.cmd.normal({ bang = true, args = { key } })
      end
      return
    end
    local hdl = lang == "systemverilog" or lang == "vhdl"
    local captures = block and "@block.outer" or (hdl and { "@guts.unit.outer", "@function.outer" } or "@function.outer")
    require("nvim-treesitter-textobjects.move")[direction](captures, "textobjects")
  end
end

local keys = {
  { "]m", jump("]m", "goto_next_start", false), "Siguiente unidad o función" },
  { "[m", jump("[m", "goto_previous_start", false), "Anterior unidad o función" },
  { "]b", jump("]b", "goto_next_start", true), "Siguiente bloque" },
  { "[b", jump("[b", "goto_previous_start", true), "Anterior bloque" },
}

return {
  "nvim-treesitter/nvim-treesitter-textobjects",
  main = "nvim-treesitter-textobjects",
  opts = { move = { set_jumps = true } },
  init = function()
    vim.api.nvim_create_autocmd("FileType", {
      group = vim.api.nvim_create_augroup("GutsStructuralMoves", { clear = true }),
      callback = function(event)
        local buf = event.buf
        if vim.tbl_contains(filetypes, vim.bo[buf].filetype) then
          for _, key in ipairs(keys) do
            vim.keymap.set("n", key[1], key[2], { buffer = buf, desc = key[3] })
          end
          vim.b[buf].guts_structural_moves = true
        elseif vim.b[buf].guts_structural_moves then
          vim.b[buf].guts_structural_moves = nil
          for _, mapping in ipairs(vim.api.nvim_buf_get_keymap(buf, "n")) do
            for _, key in ipairs(keys) do
              if mapping.callback == key[2] then
                vim.keymap.del("n", key[1], { buffer = buf })
              end
            end
          end
        end
      end,
    })
  end,
}
