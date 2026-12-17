return {
  "chomosuke/typst-preview.nvim",
  ft = "typst",
  config = function()
    local typst = require("config.nvim.typst")
    local tinymist = typst.binary("tinymist")
    local websocat = typst.binary("websocat")
    local zen = vim.fn.exepath("zen")
    local health = require("config.nvim.health")
    if vim.fn.executable(tinymist) == 0 or vim.fn.executable(websocat) == 0 or zen == "" then
      health.report("typst-preview", "Faltan herramientas de vista previa Typst. Ejecuta dotfiles install.")
    end
    if zen == "" then
      zen = typst.binary("zen")
    end

    require("typst-preview").setup({
      host = "127.0.0.1",
      open_cmd = vim.fn.shellescape(zen):gsub("%%", "%%%%") .. " --new-tab '%s'",
      dependencies_bin = { tinymist = tinymist, websocat = websocat },
      get_root = typst.root,
    })
  end,
}
