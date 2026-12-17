local typst = require("config.nvim.typst")

return {
  cmd = { typst.binary("tinymist"), "lsp" },
  filetypes = { "typst" },
  root_dir = function(buf, on_dir)
    local path = vim.api.nvim_buf_get_name(buf)
    if path ~= "" then
      on_dir(typst.root(path))
    end
  end,
  settings = {
    exportPdf = "never",
    formatterMode = "typstyle",
    formatterIndentSize = 2,
  },
}
