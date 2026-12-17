local prefix = require("config.nvim.gks").enabled and "gh" or "h"

return {
  "lewis6991/gitsigns.nvim",
  event = { "BufReadPre", "BufNewFile" },
  opts = {
    current_line_blame = false,
    on_attach = function(buf)
      local gs = require("gitsigns")
      local function map(key, action, desc, mode)
        vim.keymap.set(mode or "n", key, action, { buffer = buf, desc = desc })
      end
      map("]c", function()
        if vim.wo.diff then
          vim.cmd.normal({ "]c", bang = true })
        else
          gs.nav_hunk("next")
        end
      end, "Cambio siguiente")
      map("[c", function()
        if vim.wo.diff then
          vim.cmd.normal({ "[c", bang = true })
        else
          gs.nav_hunk("prev")
        end
      end, "Cambio anterior")
      map("<leader>" .. prefix .. "s", gs.stage_hunk, "Stage hunk")
      map("<leader>" .. prefix .. "r", gs.reset_hunk, "Restaurar hunk")
      map("<leader>" .. prefix .. "p", gs.preview_hunk, "Ver hunk")
      map("<leader>" .. prefix .. "b", gs.blame_line, "Autor de línea")
      map("<leader>" .. prefix .. "B", gs.toggle_current_line_blame, "Alternar blame")
      map("<leader>" .. prefix .. "d", gs.diffthis, "Diff del archivo")
      map("<leader>" .. prefix .. "s", function()
        gs.stage_hunk({ vim.fn.line("."), vim.fn.line("v") })
      end, "Stage selección", "x")
      map("<leader>" .. prefix .. "r", function()
        gs.reset_hunk({ vim.fn.line("."), vim.fn.line("v") })
      end, "Restaurar selección", "x")
    end,
  },
}
