-- Inventario local de Mason: recibo real, proveedor y version observada
-- cuando el ejecutable admite una consulta no interactiva. No refresca.
local M = {}

local function read_bytes(path, limit)
  local stat = vim.uv.fs_lstat(path)
  if not stat or stat.type ~= "file" or stat.size > limit then
    return nil
  end
  local fd = vim.uv.fs_open(path, "r", 0)
  if not fd then
    return nil
  end
  local content = vim.uv.fs_read(fd, stat.size, 0)
  vim.uv.fs_close(fd)
  return content
end

local function read_json(path)
  local content = read_bytes(path, 16 * 1024 * 1024)
  if not content then
    return nil
  end
  local ok, decoded = pcall(vim.json.decode, content)
  return ok and type(decoded) == "table" and decoded or nil
end

local function token(value)
  return type(value) == "string" and value:match("^[%w_.%-]+$") and value or "-"
end

local function field(value)
  return tostring(value or "-"):gsub("\\", "\\\\"):gsub("\t", "\\t"):gsub("\r", "\\r"):gsub("\n", "\\n")
end

local function row(values)
  local result = {}
  for i, value in ipairs(values) do
    result[i] = field(value)
  end
  return table.concat(result, "\t")
end

local safe_version = {
  ["lua-language-server"] = true,
  stylua = true,
  shfmt = true,
  ruff = true,
  ["vhdl-style-guide"] = true,
}

local function probe(item)
  if not safe_version[item.name] or not item.available or item.external or item.path == "" then
    return "-"
  end
  local ok, result = pcall(function()
    return vim.system({ item.path, "--version" }, { text = true, timeout = 2000 }):wait()
  end)
  if not ok or result.code ~= 0 then
    return "-"
  end
  return (result.stdout or ""):match("(%d+%.%d+%.%d+)") or "-"
end

function M.collect(observe)
  local root = vim.fs.normalize(require("mason.settings").current.install_root_dir)
  local reg = root .. "/registries/github/mason-org/mason-registry/"
  local info = read_json(reg .. "info.json")
  local data = read_bytes(reg .. "registry.json", 16 * 1024 * 1024)
  local version = info and token(info.version) or "-"
  local lines = {
    "# dotfiles-mason-inventory schema=1",
    row({ "registry-cache", "github:mason-org/mason-registry", version, data and vim.fn.sha256(data) or "-" }),
    "package\ttarget\texecutable\tprovider\treceipt-version\tobserved-cli\tstatus\tsource-purl\treceipt-registry\tpath",
  }
  for _, item in ipairs(require("config.nvim.tools").status()) do
    local receipt = read_json(root .. "/packages/" .. item.name .. "/mason-receipt.json")
    local source = receipt and (receipt.source or receipt.primary_source)
    local purl = type(source) == "table" and source.id or "-"
    -- No se guardan opciones de instalacion, URLs arbitrarias ni credenciales.
    if type(purl) ~= "string" or not purl:match("^pkg:[%w%-]+/[%w%._/%-]+@[%w%._%-]+$") then
      purl = "-"
    end
    local installed = token(item.version or purl:match("@([^@]+)$"))
    local recorded_registry = receipt and type(receipt.registry) == "table" and token(receipt.registry.version) or "-"
    local provider = not item.available and "absent" or item.external and "external" or "mason"
    local observed = observe and probe(item) or "-"
    local status = not item.available and "absent" or item.external and "external-unverified"
      or installed == "-" and "receipt-missing" or installed:gsub("^v", "") ~= item.target:gsub("^v", "") and "drift" or "receipt-match"
    if provider == "mason" and observed ~= "-" and observed ~= item.target:gsub("^v", "") then
      status = "observed-drift"
    end
    lines[#lines + 1] = row({
      item.name, item.target, item.executable, provider, installed, observed, status,
      purl, recorded_registry, item.path ~= "" and item.path or "-",
    })
  end
  return lines
end

function M.write(path)
  assert(path and path ~= "", "Ruta de inventario Mason no declarada")
  assert(vim.fn.writefile(M.collect(true), path) == 0, "No se pudo escribir inventario Mason")
end

return M
