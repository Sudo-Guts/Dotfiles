local M = {}

function M.run(test, fixture, attached)
  test("N4 Typst, Tinymist, Typstyle, snippets y PDF", function()
    local buf, path = fixture("n4 Typst.typ", {
      "= Validación N4",
      "$ sum_(i=1)^n i = (n (n+1))/2 $",
      "#table(columns:2,[A],[B])",
      "```verilog",
      "always @(posedge clk) q <= d;",
      "```",
    })
    assert(vim.bo[buf].filetype == "typst" and vim.bo[buf].shiftwidth == 2)
    assert(vim.treesitter.highlighter.active[buf], "Resaltado Typst ausente")
    assert(not vim.treesitter.get_parser(buf):parse()[1]:root():has_error())
    for _, key in ipairs({ "tp", "tb", "ts" }) do
      assert(vim.fn.maparg("<leader>" .. key, "n", false, true).buffer == 1)
    end
    assert(package.loaded["typst-preview"])
    local client = attached(buf, "tinymist")
    assert(#vim.lsp.get_clients({ bufnr = buf }) == 1)
    assert(client.config.settings.formatterMode == "typstyle")
    assert(vim.wait(5000, function()
      local cli, use_lsp = require("conform").list_formatters_to_run(buf)
      return #cli == 0 and use_lsp
    end, 50), "Tinymist no registró Typstyle")
    local finished, problem
    require("conform").format({ bufnr = buf, async = true }, function(err)
      finished, problem = true, err
    end)
    assert(vim.wait(5000, function() return finished end))
    assert(not problem, problem)
    local text = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
    assert(text:find("columns: 2", 1, true) and text:find("q <= d;", 1, true), text)
    local snippets = require("luasnip").get_snippets("typst")
    for _, trigger in ipairs({ "tyeq", "tytable", "tycode" }) do
      assert(vim.iter(snippets):any(function(s) return s.trigger == trigger end))
    end

    vim.api.nvim_feedkeys(vim.g.mapleader .. "tb", "xt", false)
    local pdf = path:gsub("%.typ$", ".pdf")
    assert(vim.wait(10000, function()
      local info = vim.uv.fs_stat(pdf)
      return info and info.size > 5
    end, 50), "No se produjo el PDF")
    local file = assert(io.open(pdf, "rb"))
    local signature = file:read(5)
    file:close()
    assert(signature == "%PDF-")
  end)
end

return M
