local M = {}
local rules = {
  "always-comb",
  "explicit-parameter-storage-type",
  "unpacked-dimensions-range-ordering",
}

local function diagnostic_counts(buf)
  local counts = {}
  for _, diagnostic in ipairs(vim.diagnostic.get(buf)) do
    assert(diagnostic.source == "verible", "El buffer HDL recibió otro productor de diagnósticos")
    local rule = diagnostic.code or diagnostic.message:gsub(" %(fix available%)$", ""):match("%[([%w-]+)%]$")
    if rule then
      counts[rule] = (counts[rule] or 0) + 1
    end
  end
  return counts
end

local function source(name, sv, legacy_comb)
  local word = sv and "logic" or "reg"
  return {
    "module " .. name .. " (input wire clk, input wire rst, output " .. word .. " state);",
    "  localparam IMEM_DEPTH = 256;",
    "  " .. word .. " [31:0] imem [0:IMEM_DEPTH-1];",
    "  " .. word .. " next_state;",
    "  wire result;",
    "  n2_leaf u_leaf (.in_i(state), .out_o(result));",
    "  " .. (legacy_comb and "always @*" or "always_comb") .. " begin",
    "    case (state)",
    "      1'b0: next_state = result;",
    "      default: next_state = 1'b0;",
    "    endcase",
    "  end",
    "  " .. (sv and "always_ff" or "always") .. " @(posedge clk) begin",
    "    if (rst) state <= 1'b0;",
    "    else state <= next_state;",
    "  end",
    "endmodule ", -- El aviso no-trailing-spaces sigue activo en los dos perfiles.
  }
end

function M.run(test, temporary, attached)
  test("N2 perfiles Verible, diagnóstico único y sintaxis", function()
    local project = temporary .. "/n2"
    vim.fn.mkdir(project .. "/RTL", "p")
    vim.fn.mkdir(project .. "/SIM", "p")
    vim.fn.writefile({
      "module n2_leaf (input wire in_i, output wire out_o);",
      "  assign out_o = in_i;",
      "endmodule",
    }, project .. "/RTL/n2_leaf.v")
    local cases = {
      { "legacy", ".v", "verilog", false, true },
      { "modern", ".sv", "systemverilog", true, false },
      { "legacy_header", ".vh", "verilog", false, true },
      { "modern_header", ".svh", "systemverilog", true, true },
    }
    for _, item in ipairs(cases) do
      item.path = project .. "/RTL/" .. item[1] .. item[2]
      vim.fn.writefile(source(item[1], item[4], item[5]), item.path)
    end
    for _, ft in ipairs({ "verilog", "systemverilog" }) do
      local path = project .. "/RTL/broken_" .. ft .. (ft == "verilog" and ".v" or ".sv")
      vim.fn.writefile({ "module broken_" .. ft .. ";", "  wire x;", "  assign x = ;", "endmodule" }, path)
    end

    local shared_client
    local first_win
    for index, item in ipairs(cases) do
      if index == 2 then
        vim.cmd.vsplit(vim.fn.fnameescape(item.path))
      else
        vim.cmd.edit(vim.fn.fnameescape(item.path))
      end
      local buf = vim.api.nvim_get_current_buf()
      assert(vim.bo[buf].filetype == item[3], "Filetype incorrecto para " .. item[2])
      local client = attached(buf, "verible")
      assert(not shared_client or shared_client.id == client.id, "Dos clientes Verible para el mismo RTL")
      shared_client = client
      assert(vim.wait(5000, function()
        return diagnostic_counts(buf)["no-trailing-spaces"]
      end), "Verible no emitió el aviso de control")
      local counts = diagnostic_counts(buf)
      assert(counts["no-trailing-spaces"] == 1, "Diagnóstico duplicado")
      for _, rule in ipairs(rules) do
        local expected = item[4] and (rule ~= "always-comb" or item[5]) and 1 or nil
        assert(counts[rule] == expected, item[2] .. ": " .. rule .. " = " .. tostring(counts[rule]))
      end
      assert(#vim.diagnostic.get(buf, { severity = vim.diagnostic.severity.ERROR }) == 0)
      if index == 1 then
        first_win = vim.api.nvim_get_current_win()
      elseif index == 2 then
        assert(vim.api.nvim_win_get_buf(first_win) ~= buf, "Verilog y SystemVerilog deben quedar visibles a la vez")
        assert(vim.bo[vim.api.nvim_win_get_buf(first_win)].filetype == "verilog")
        local response = assert(client:request_sync("textDocument/definition", {
          textDocument = { uri = vim.uri_from_bufnr(buf) },
          position = { line = 5, character = 4 },
        }, 5000, buf))
        assert(not response.err, vim.inspect(response.err))
        assert(vim.inspect(response.result):find("n2_leaf.v", 1, true), "Sin definición de la instancia mixta")
        assert(client:supports_method("textDocument/formatting", buf))
      end
    end
    vim.api.nvim_set_current_win(first_win)
    local changed = vim.api.nvim_get_current_buf()
    vim.bo[changed].filetype = "systemverilog"
    vim.api.nvim_buf_set_lines(changed, -1, -1, false, { "// El filetype tiene prioridad." })
    assert(vim.wait(5000, function()
      local counts = diagnostic_counts(changed)
      return vim.iter(rules):all(function(rule) return counts[rule] == 1 end)
    end), "Un .v con filetype systemverilog no recibió el perfil SystemVerilog")
    vim.bo[changed].modified = false
    vim.cmd.wincmd("w")

    for _, ft in ipairs({ "verilog", "systemverilog" }) do
      vim.cmd.edit(vim.fn.fnameescape(project .. "/RTL/broken_" .. ft .. (ft == "verilog" and ".v" or ".sv")))
      local buf = vim.api.nvim_get_current_buf()
      assert(attached(buf, "verible").id == shared_client.id)
      assert(vim.wait(5000, function()
        return #vim.diagnostic.get(buf, { severity = vim.diagnostic.severity.ERROR }) > 0
      end), "Error sintáctico omitido en " .. ft)
    end
  end)
end

return M
