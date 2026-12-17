local M = {}
local builds = {}

function M.binary(name)
  return vim.fs.joinpath(vim.env.HOME, ".local", "bin", name)
end

function M.root(path)
  local directory = vim.fs.dirname(path)
  local marker = vim.fs.find({ "typst.toml", ".git" }, { path = directory, upward = true })[1]
  return marker and vim.fs.dirname(marker) or directory
end

function M.preview(command)
  if vim.fn.exists(":" .. command) ~= 2
    or vim.fn.executable(M.binary("tinymist")) == 0
    or vim.fn.executable(M.binary("websocat")) == 0
    or vim.fn.executable("zen") == 0 then
    vim.notify("Vista previa Typst no disponible. Ejecuta dotfiles install.", vim.log.levels.WARN)
    return
  end
  vim.cmd(command)
end

function M.compile()
  local path = vim.api.nvim_buf_get_name(0)
  if path == "" then
    vim.notify("Guarda el documento .typ antes de compilar.", vim.log.levels.WARN)
    return
  end
  if builds[path] then
    vim.notify("Ya hay una compilación de este documento.", vim.log.levels.WARN)
    return
  end
  local typst = M.binary("typst")
  if vim.fn.executable(typst) == 0 then
    vim.notify("Falta Typst CLI. Ejecuta dotfiles install.", vim.log.levels.WARN)
    return
  end

  local saved, err = pcall(vim.cmd.update)
  if not saved then
    vim.notify(tostring(err), vim.log.levels.ERROR)
    return
  end
  local output = vim.fn.fnamemodify(path, ":r") .. ".pdf"
  builds[path] = vim.system({ typst, "compile", "--root", M.root(path), path, output },
    { text = true }, vim.schedule_wrap(function(result)
      builds[path] = nil
      if result.code == 0 then
        vim.notify("PDF generado en " .. output)
      else
        vim.notify("Falló la compilación Typst\n" .. vim.trim(result.stderr or ""), vim.log.levels.ERROR)
      end
    end))
end

return M
