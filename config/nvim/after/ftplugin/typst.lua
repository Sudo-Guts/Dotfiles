local typst = require("languages.typst")

vim.opt_local.expandtab = true
vim.opt_local.shiftwidth = 2
vim.opt_local.softtabstop = 2

local maps = {
  { "<leader>tp", function() typst.preview("TypstPreviewToggle") end, "Alternar vista previa Typst" },
  { "<leader>tb", typst.compile, "Compilar Typst a PDF" },
  { "<leader>ts", function() typst.preview("TypstPreviewStop") end, "Detener vista previa Typst" },
}
local buf = vim.api.nvim_get_current_buf()
for _, map in ipairs(maps) do
  vim.keymap.set("n", map[1], map[2], { buffer = buf, desc = map[3] })
end

vim.api.nvim_create_autocmd("FileType", {
  buffer = buf,
  callback = function()
    if vim.bo[buf].filetype == "typst" then
      return
    end
    for _, mapping in ipairs(vim.api.nvim_buf_get_keymap(buf, "n")) do
      for _, map in ipairs(maps) do
        if mapping.callback == map[2] then
          vim.keymap.del("n", map[1], { buffer = buf })
        end
      end
    end
    return true
  end,
})

local undo = "setlocal expandtab< shiftwidth< softtabstop<"
vim.b.undo_ftplugin = vim.b.undo_ftplugin and vim.b.undo_ftplugin .. " | " .. undo or undo
