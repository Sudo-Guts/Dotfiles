local typst = require("config.nvim.typst")

vim.opt_local.expandtab = true
vim.opt_local.shiftwidth = 2
vim.opt_local.softtabstop = 2

local maps = {
  { "<leader>tp", function() typst.preview("TypstPreviewToggle") end, "Alternar vista previa Typst" },
  { "<leader>tb", typst.compile, "Compilar Typst a PDF" },
  { "<leader>ts", function() typst.preview("TypstPreviewStop") end, "Detener vista previa Typst" },
}
for _, map in ipairs(maps) do
  vim.keymap.set("n", map[1], map[2], { buffer = true, desc = map[3] })
end

local undo = "setlocal expandtab< shiftwidth< softtabstop<"
  .. " | silent! nunmap <buffer> <leader>tp"
  .. " | silent! nunmap <buffer> <leader>tb"
  .. " | silent! nunmap <buffer> <leader>ts"
vim.b.undo_ftplugin = vim.b.undo_ftplugin and vim.b.undo_ftplugin .. " | " .. undo or undo
