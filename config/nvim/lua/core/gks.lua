local M = {}

M.enabled = vim.g.dotfiles_gks ~= false and vim.g.dotfiles_gks ~= 0

local function resize()
  local commands = {
    h = "vertical resize -3",
    l = "vertical resize +3",
    j = "resize +3",
    k = "resize -3",
  }
  while true do
    vim.api.nvim_echo({ { "Redimensionar con hjkl · Esc para salir" } }, false, {})
    local key = vim.fn.getcharstr()
    if key == "\27" then
      vim.cmd.redraw()
      return
    end
    if commands[key] then
      vim.cmd(commands[key])
      vim.cmd.redraw()
    end
  end
end

local function close_window()
  local window = vim.api.nvim_get_current_win()
  if vim.api.nvim_win_get_config(window).relative == "" and vim.fn.winnr("$") == 1 and vim.fn.tabpagenr("$") == 1 then
    vim.notify("Se conserva la última ventana", vim.log.levels.INFO)
    return
  end
  local buffer = vim.api.nvim_win_get_buf(window)
  local hidden = vim.bo[buffer].bufhidden
  if vim.bo[buffer].modified and hidden ~= "" and hidden ~= "hide" and #vim.fn.win_findbuf(buffer) == 1 then
    vim.notify("Guarda el buffer antes de cerrar su última vista", vim.log.levels.WARN)
    return
  end
  vim.cmd.close()
end

function M.setup()
  local function map(key, action, description)
    vim.keymap.set("n", "<leader>" .. key, action, { desc = description })
  end
  map("<Del>", close_window, "Cerrar ventana")
  map("w", resize, "Redimensionar ventana")
  if not M.enabled then
    return
  end
  for _, key in ipairs({ "h", "j", "k", "l" }) do
    map(key, "<C-w>" .. key, "Enfocar ventana " .. key)
    map(key:upper(), "<C-w>" .. key:upper(), "Mover ventana " .. key)
  end
  map("<CR>", "<Cmd>rightbelow vsplit<CR>", "Crear vista vertical del buffer")
  map("x", "<Cmd>vsplit<CR>", "Dividir izquierda/derecha")
  map("y", "<Cmd>split<CR>", "Dividir arriba/abajo")
  map(",", "<Cmd>bprevious<CR>", "Buffer anterior")
  map(".", "<Cmd>bnext<CR>", "Buffer siguiente")
end

return M
