return {
  "smjonas/inc-rename.nvim",
  cmd = "IncRename",
  keys = {
    {
      "<leader>cn",
      function()
        if #vim.lsp.get_clients({ bufnr = 0, method = "textDocument/rename" }) == 0 then
          vim.notify("El servidor LSP de este buffer no ofrece renombrado.", vim.log.levels.WARN)
          return
        end
        vim.api.nvim_feedkeys(":IncRename " .. vim.fn.expand("<cword>"), "n", false)
      end,
      desc = "Renombrar símbolo con vista previa",
    },
  },
  opts = {},
}
