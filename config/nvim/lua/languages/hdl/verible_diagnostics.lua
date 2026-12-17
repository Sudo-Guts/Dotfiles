local M = {}

local excluded_rules = {
  verilog = {
    ["always-comb"] = true,
    ["explicit-parameter-storage-type"] = true,
    ["unpacked-dimensions-range-ordering"] = true,
  },
}

local function filter(uri, diagnostics)
  local buf = vim.uri_to_bufnr(uri)
  local excluded = excluded_rules[vim.bo[buf].filetype]
  if not excluded then
    return diagnostics
  end

  return vim.tbl_filter(function(diagnostic)
    -- Esta versión de Verible pone el nombre de la regla al final del mensaje.
    local rule = diagnostic.code or diagnostic.message:gsub(" %(fix available%)$", ""):match("%[([%w-]+)%]$")
    return not (
      diagnostic.source == "verible"
      and diagnostic.severity == vim.lsp.protocol.DiagnosticSeverity.Warning
      and excluded[rule]
    )
  end, diagnostics)
end

function M.pull(err, result, ctx)
  if result and result.kind == "full" then
    result = vim.tbl_extend("force", result, {
      items = filter(ctx.params.textDocument.uri, result.items),
    })
  end
  vim.lsp.diagnostic.on_diagnostic(err, result, ctx)
end

function M.push(err, params, ctx)
  local client = vim.lsp.get_client_by_id(ctx.client_id)
  -- Con diagnósticos pull activos, omitir la copia push del mismo servidor.
  if client and client:supports_method("textDocument/diagnostic") then
    return
  end

  if params then
    params = vim.tbl_extend("force", params, { diagnostics = filter(params.uri, params.diagnostics) })
    vim.lsp.diagnostic.on_publish_diagnostics(err, params, ctx)
  end
end

return M
