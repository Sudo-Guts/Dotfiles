local M = {}

function M.run(test, fixture)
  local lines = {
    'module n3(input clk, input [3:0] i, input d, output reg q);',
    '  always @(posedge clk) begin',
    '    if (i <= 4 && i >= 1)',
    '      q <= d;',
    '    q = d; // <=',
    '    $display("<= appears in this string");',
    '  end',
    'endmodule',
  }

  for _, extension in ipairs({ "v", "sv" }) do
    test("N4.2 operadores ASCII ." .. extension, function()
      local buf, path = fixture("RTL/n3." .. extension, lines)
      local query = vim.treesitter.query.get("systemverilog", "highlights")
      local parser = vim.treesitter.get_parser(buf)
      for _, node, meta in query:iter_captures(parser:parse()[1]:root(), buf) do
        if vim.treesitter.get_node_text(node, buf) == "<=" then
          assert(not meta.conceal, "El token <= tiene conceal")
        end
      end
      assert(vim.deep_equal(vim.api.nvim_buf_get_lines(buf, 0, -1, false), lines))
      assert(vim.deep_equal(vim.fn.readfile(path), lines))
      assert(vim.fn.maparg("<leader>to", "n") == "")
      assert(vim.fn.maparg("<leader>tw", "n") ~= "")
      assert(vim.fn.maparg("<leader>tp", "n") == "")
    end)
  end

  test("N3 portapapeles y registros nativos", function()
    local old = vim.g.clipboard
    local lines, regtype
    local ok, err = xpcall(function()
      local function copy(value, kind)
        lines, regtype = value, kind
      end
      local function paste()
        return { lines, regtype }
      end
      vim.g.clipboard = {
        name = "Prueba N3",
        copy = { ["+"] = copy, ["*"] = copy },
        paste = { ["+"] = paste, ["*"] = paste },
        cache_enabled = 0,
      }
      vim.g.loaded_clipboard_provider = nil
      vim.cmd.runtime("autoload/provider/clipboard.vim")
      local function keys(value)
        vim.api.nvim_feedkeys(vim.keycode(value), "xt", false)
      end

      local original = { "  if (i <= 4)", "    q <= d;", "remove me", "tail" }
      local buf = fixture("guts-clipboard.lua", original)
      keys("gg2yy")
      assert(vim.deep_equal(lines, { original[1], original[2], "" }) and regtype == "V", vim.inspect(lines))
      assert(vim.fn.getreg("0") == table.concat({ original[1], original[2], "" }, "\n"))
      keys("3Gdd")
      assert(vim.fn.getreg("1") == "remove me\n")
      assert(lines[2] == original[2])
      keys("ggcwNEW<Esc>")
      assert(lines[1] == original[1])
      keys([[G"ayyG"ap]])
      assert(vim.fn.getreg("a") == "tail\n")
      assert(lines[2] == original[2])
      keys('G"_dd')
      assert(lines[2] == original[2])
      keys("gg2P")
      assert(vim.deep_equal(vim.api.nvim_buf_get_lines(buf, 0, 4, false),
        { original[1], original[2], original[1], original[2] }))

      copy({ "external" }, "v")
      keys("^viwP")
      assert(vim.api.nvim_get_current_line() == "  external (i <= 4)")
      assert(vim.deep_equal(lines, { "external" }))
      keys([[G0p]])
      assert(vim.api.nvim_get_current_line() == "texternalail")
      keys("G$.")
      assert(vim.api.nvim_get_current_line() == "texternalailexternal")
      keys("gg0vly")
      assert(regtype == "v" and lines[1] == "  ")
      vim.fn.setreg('"', "local")
      keys('G0""p')
      assert(vim.api.nvim_get_current_line():sub(2, 6) == "local")
      assert(vim.o.clipboard == "")
      assert(vim.fn.maparg("<C-S-c>", "x") == "" and vim.fn.maparg("<C-S-v>", "n") == "")
    end, debug.traceback)
    vim.g.clipboard = old
    vim.g.loaded_clipboard_provider = nil
    vim.cmd.runtime("autoload/provider/clipboard.vim")
    assert(ok, err)
  end)
end

return M
