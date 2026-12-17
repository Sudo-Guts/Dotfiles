local M = {}

function M.deferred()
    local plugins = require("lazy.core.config").plugins
    for _, name in ipairs({
        "mini.pairs", "mini.surround", "inc-rename.nvim", "nvim-treesitter-context",
        "nvim-treesitter-textobjects", "aerial.nvim", "todo-comments.nvim",
    }) do
        assert(not plugins[name]._.loaded, "Carga prematura de " .. name)
    end
end

local function keys(input)
    vim.api.nvim_feedkeys(vim.keycode(input), "xt", false)
end

local cases = {
    { "RTL/n1.v", "verilog", "verible", "n1_demo",
        { "module n1_demo(input clk);", "  reg flag;", "  always @(posedge clk) begin",
          "    flag <= !flag; // TODO: test", "  end", "endmodule" }, 4, 4, 3 },
    { "RTL/n1.sv", "systemverilog", "verible", "n1_demo_sv",
        { "module n1_demo_sv(input logic clk);", "  logic flag;", "  always_ff @(posedge clk) begin",
          "    flag <= !flag; // TODO: test", "  end", "endmodule" }, 4, 4, 3 },
    { "RTL/n1.vhd", "vhdl", "vhdl_ls", "n1_counter",
        { "entity n1_demo_vhdl is", "end entity;", "architecture rtl of n1_demo_vhdl is",
          "  signal flag : boolean := false;", "begin", "  n1_counter : process is", "  begin",
          "    flag <= not flag; -- TODO: test", "    wait;", "  end process;", "end architecture;" }, 8, 4, 6 },
    { "n1.c", "c", "clangd", "n1_demo",
        { "int n1_demo(int flag) {", "  int offset = 1;", "  // Add offset",
          "  return flag + offset; // TODO: test", "}" }, 4, 9, 1 },
    { "n1.cpp", "cpp", "clangd", "n1_demo",
        { "int n1_demo(int flag) {", "  int offset = 1;", "  // Add offset",
          "  return flag + offset; // TODO: test", "}" }, 4, 9, 1 },
    { "n1.py", "python", "pyright", "n1_demo",
        { "def n1_demo(flag: int) -> int:", "    offset = 1", "    # Add offset",
          "    return flag + offset  # TODO: test" }, 4, 11, 1 },
}

local function check_whitespace(fixture)
  local buf, path = fixture("n1-spaces.txt", { "two words  " })
  local original = vim.fn.readfile(path)
  local win = vim.api.nvim_get_current_win()
  local listchars = vim.wo[win].listchars
  assert(vim.wo[win].list and vim.opt.listchars:get().space)
  assert(vim.api.nvim_get_hl(0, { name = "Whitespace" }).fg)

  keys("<Space>tw")
  assert(not vim.wo[win].list)
  vim.cmd.split()
  local split = vim.api.nvim_get_current_win()
  assert(vim.wo[split].list and not vim.wo[win].list)

  local modes = {}
  local observer = vim.api.nvim_create_autocmd("ModeChanged", {
    callback = function()
      modes[vim.v.event.new_mode] = { vim.wo[split].list, vim.wo[win].list }
    end,
  })
  keys("i<Esc>v<Esc>V<Esc><C-v><Esc>R<Esc>:<Esc>")
  vim.api.nvim_del_autocmd(observer)
  for _, mode in ipairs({ "i", "v", "V", "\22", "R", "c" }) do
    assert(vim.deep_equal(modes[mode], { false, false }), "Marcadores visibles en " .. mode)
  end
  assert(vim.deep_equal(modes.n, { true, false }), "Normal no recuperó los marcadores")

  local other = vim.api.nvim_create_buf(true, false)
  vim.api.nvim_win_set_buf(split, other)
  assert(vim.wo[split].list, "Cambio a otro buffer de edición")
  for _, ft in ipairs({ "alpha", "oil", "TelescopePrompt", "TelescopeResults" }) do
    local special = vim.api.nvim_create_buf(false, false)
    vim.bo[special].filetype = ft
    vim.api.nvim_win_set_buf(split, special)
    assert(not vim.wo[split].list, "Marcadores visibles en " .. ft)
    keys("<Space>tw")
    vim.api.nvim_win_set_buf(split, other)
    assert(vim.wo[split].list, "El atajo en un buffer especial cambió la preferencia")
    vim.api.nvim_buf_delete(special, { force = true })
  end
  local preview = vim.api.nvim_create_buf(false, true)
  vim.bo[preview].filetype = "python"
  vim.api.nvim_win_set_buf(split, preview)
  assert(not vim.wo[split].list, "Marcadores visibles en la vista previa")
  vim.api.nvim_win_close(split, false)
  vim.api.nvim_buf_delete(other, { force = true })
  vim.api.nvim_buf_delete(preview, { force = true })

  assert(vim.api.nvim_get_current_win() == win and not vim.wo[win].list)
  keys("<Space>tw")
  assert(vim.wo[win].list and vim.wo[win].listchars == listchars)
  assert(not vim.bo[buf].modified and vim.deep_equal(vim.fn.readfile(path), original))
end

function M.run(test, fixture, attached)
    test("N1 espacios por modo, buffer y ventana", function()
        check_whitespace(fixture)
    end)

    test("N1 delimitadores y cierre de pares", function()
        local buf = fixture("n1-pairs.txt", { "" })
        vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "signal" })
        vim.api.nvim_win_set_cursor(0, { 1, 0 })
        keys("gzaiw)")
        assert(vim.fn.getline(1) == "(signal)", vim.fn.getline(1))
        keys("gzd)")
        assert(vim.fn.getline(1) == "signal", vim.fn.getline(1))
        vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "" })
        keys("i(<Esc>")
        assert(vim.fn.getline(1) == "()", vim.fn.getline(1))
        vim.bo[buf].modified = false
    end)

    for _, item in ipairs(cases) do
        local path, ft, server, symbol, lines, row, col, block = unpack(item)
        test("N1 estructura y LSP de " .. ft, function()
            local buf = fixture(path, lines)
            local lang = vim.treesitter.language.get_lang(ft)
            local parser = vim.treesitter.get_parser(buf)
            local tree = assert(parser:parse()[1])
            assert(not tree:root():has_error(), "Fixture con errores de sintaxis")
            for _, group in ipairs({ "context", "textobjects", "aerial" }) do
                assert(vim.treesitter.query.get(lang, group), "Falta consulta " .. group)
            end
            vim.api.nvim_win_set_cursor(0, { row, col })
            local hdl = vim.tbl_contains({ "verilog", "systemverilog", "vhdl" }, ft)
            local ai = require("mini.ai")
            local outer = assert(ai.find_textobject("a", hdl and "U" or "F", { search_method = "cover" }))
            assert(outer.from.line <= block and outer.to.line >= row)
            local win = vim.api.nvim_get_current_win()
            local view, scrolloff = vim.fn.winsaveview(), vim.wo.scrolloff
            vim.wo.scrolloff = 0
            vim.fn.winrestview({ topline = row - 1, lnum = row, col = col })
            local context = require("treesitter-context.context").get(win)
            vim.fn.winrestview(view)
            vim.wo.scrolloff = scrolloff
            assert(context and #context > 0, "Sin contexto estructural al desplazar la vista")
            assert(ai.find_textobject("i", hdl and "B" or "F", { search_method = "cover" }))
            if hdl then
                local region = assert(ai.find_textobject("a", "B", { search_method = "cover" }))
                assert(region.from.line <= block and region.to.line >= row)
                vim.api.nvim_win_set_cursor(0, { 1, 0 })
                keys("<Space>nb")
                assert(vim.api.nvim_win_get_cursor(0)[1] == block)
            end
            local aerial = require("aerial")
            aerial.sync_load()
            require("aerial.backends.treesitter").fetch_symbols_sync(buf)
            aerial.open({ focus = false })
            assert(vim.wait(2000, function()
                for _, window in ipairs(vim.api.nvim_list_wins()) do
                    local outline = vim.api.nvim_win_get_buf(window)
                    if vim.bo[outline].filetype == "aerial" then
                        local contents = table.concat(vim.api.nvim_buf_get_lines(outline, 0, -1, false), "\n")
                        if contents:find(symbol, 1, true) then
                            return true
                        end
                    end
                end
                return false
            end), "Aerial no mostró " .. symbol)
            aerial.close()
            local todo = require("todo-comments")
            assert(todo and require("todo-comments.highlight").match(lines[row]), "TODO sin detectar")

            local client = attached(buf, server)
            vim.api.nvim_win_set_cursor(0, { row, col })
            assert(vim.fn.expand("<cword>") == "flag")
            if client:supports_method("textDocument/rename", buf) then
                vim.cmd.IncRename("renamed_flag")
                assert(vim.wait(6000, function()
                    return vim.api.nvim_buf_get_lines(buf, row - 1, row, false)[1]:find("renamed_flag", 1, true)
                end), server .. " anunció rename pero no aplicó la edición")
                print("N1 rename real: " .. ft .. " / " .. server)
            else
                print("N1 rename no anunciado: " .. ft .. " / " .. server)
            end
            vim.bo[buf].modified = false
        end)
    end
end

return M
